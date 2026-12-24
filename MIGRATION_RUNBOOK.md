# DataSync S3 Migration Runbook

This runbook is the repeatable pattern for migrating S3 data with AWS Datasync.

Deployment boundary:

- DataSync resources from this module (IAM role, locations, tasks, task reports config) are provisioned in Core Cloud.
- ACP is used to pre-wire source bucket and source KMS access only.

## Step-by-Step

### 1. Decide the DataSync Role ARN First

Summary:
Decide one exact DataSync role ARN before any bucket or KMS policy updates.
This is required because bucket and KMS permissions must already trust that ARN before DataSync resources are applied.
This step is decision-only; you set module inputs in later steps.

Role context:

- This is the single IAM role assumed by `datasync.amazonaws.com` for this migration.
- It is used for source bucket read, destination/report bucket write, KMS decrypt/encrypt, and DataSync task logging.

Steps:

1. Choose role naming mode:
	- Option A: set a fixed `datasync_role_name`.
	- Option B: omit `datasync_role_name`. The module default is the source and destination bucket names plus a hash of the pair, up to 64 characters. The hash is computed by Terraform, so use option A when the ARN must be known before the first apply, as it must be here.
2. Compute and record the planned role ARN as `arn:aws:iam::<datasync-account-id>:role/service-role/<role-name>`.

Success Criteria:

- one planned DataSync role ARN is recorded

### 2. Update source bucket Bucket/KMS Policies in ACP

Summary:
Pre-wire source read/decrypt access in ACP before creating DataSync resources.

Steps:

1. Raise a request to the ACP support team to apply the source Terraform change.

Context for ACP support team implementation:

- use [acp-tf-s3](https://github.com/UKHomeOffice/acp-tf-s3) for source bucket and source KMS policy updates
- set `datasync_source_access_enabled = true`
- set `datasync_source_role_arns = ["<planned-datasync-role-arn>"]`
- confirm and return the source KMS key ARN used by the source bucket encryption

Success Criteria:

- source bucket policy allows the planned DataSync role ARN
- source KMS policy allows the planned DataSync role ARN
- source KMS key ARN is confirmed and recorded for DataSync module inputs

### 3. Provision destination and report buckets in Core Cloud

Summary:
Create destination and report buckets with KMS and pre-wired DataSync access.

Steps:

1. Use [core-cloud-s3-tf-module](https://github.com/Home-Office-Digital/core-cloud-s3-tf-module/) to create both destination and report buckets with KMS keys.
2. Set `datasync_role_arns` to the planned DataSync role ARN for both stacks.
3. Apply destination and report stacks using your GitHub Actions reusable Terraform workflow.

Success Criteria:

- destination bucket exists
- destination KMS key exists
- destination bucket policy allows the planned DataSync role ARN
- destination KMS policy allows the planned DataSync role ARN
- report bucket exists
- report KMS key exists
- report bucket policy allows the planned DataSync role ARN
- report KMS policy allows the planned DataSync role ARN

### 4. Provision DataSync Resources using Terraform Module

Summary:
Create the DataSync role, locations, and tasks in Core Cloud by applying a Core Cloud root stack that consumes this module.

Steps:

1. In your root stack, define this module:

This is an example configuration. The module is configurable for different migration patterns. For full input and output details, see module README.

```hcl
module "s3_datasync" {
	source = "git::https://github.com/Home-Office-Digital/core-cloud-s3-datasync-tf-module.git?ref=<commit SHA of the release>" # <release tag>

	# Optional: set for fixed ARN naming, or omit to use module default naming.
	datasync_role_name          = "example-datasync-role-name"
	source_bucket_name            = "example-source-bucket"
	destination_bucket_name       = "example-destination-bucket"
	destination_bucket_account_id = "<destination-account-id>"
	report_bucket_name            = "example-report-bucket"
	report_bucket_account_id      = "<report-account-id>"
	datasync_kms_key_arns         = [
		"arn:aws:kms:<region>:<source-account-id>:key/<source-kms-key-id>",
		"arn:aws:kms:<region>:<destination-account-id>:key/<destination-kms-key-id>",
		"arn:aws:kms:<region>:<report-account-id>:key/<report-kms-key-id>",
	]
	tasks = [
		{
			task_name            = "example-primary-task"
			# Optional recurring run schedule.
			schedule_expression  = "cron(0 2 ? * SUN *)"
		}
	]
}
```

2. Trigger your GitHub Actions reusable Terraform workflow.

Success Criteria:

- role ARN is known and recorded
- `module.s3_datasync.aws_datasync_location_s3.source` created
- `module.s3_datasync.aws_datasync_location_s3.destination` created
- `module.s3_datasync.aws_datasync_task.this` created

### 5. Execute initial full sync

Summary:
Run the first full-scope transfer while source writes are still live.
You can execute this from the AWS Console UI.

Steps:

1. In AWS Console, go to DataSync -> Tasks -> select the task -> Start.
2. Start initial full-sync task execution(s) while source remains live.
3. Monitor completion and resolve any transfer errors.
4. Verify CloudWatch logs in `/aws/datasync` for this execution have no `ERROR`, `AccessDenied`, or checksum/verification failures.
5. Review the JSON report file in the report bucket that contains transferred files/results for this execution.
6. Review the JSON report file in the report bucket that contains verification/checksum results for this execution.
7. Record initial execution ARN(s) for audit traceability.

Success Criteria:

- initial full sync reaches `SUCCESS`
- CloudWatch logs for the execution contain no blocking errors
- transfer-results JSON report is reviewed and accepted
- verification/checksum JSON report is reviewed and accepted
- initial execution ARN(s) are recorded in change evidence

### 6. Execute cutover delta sync

Summary:
Freeze source writes, run final delta sync, and complete transfer for cutover.
You can execute this from the AWS Console UI.

Steps:

1. Freeze application writes to the source (if applicable).
2. In AWS Console, go to DataSync -> Tasks -> select the task -> Start.
3. Start final delta-sync task execution(s) to copy remaining changes.
4. Verify CloudWatch logs in `/aws/datasync` for this execution have no `ERROR`, `AccessDenied`, or checksum/verification failures.
5. Review the JSON report file in the report bucket that contains transferred files/results for this execution.
6. Review the JSON report file in the report bucket that contains verification/checksum results for this execution.
7. Record final execution ARN(s) for audit and rollback traceability.

Success Criteria:

- final delta sync reaches `SUCCESS` after write freeze
- expected object set is transferred
- CloudWatch logs for the execution contain no blocking errors
- transfer-results JSON report is reviewed and accepted
- verification/checksum JSON report is reviewed and accepted
- final execution ARN(s) are recorded in change evidence

## Failure Recovery (Fix Forward)

Steps:

1. Identify and fix root cause from CloudWatch logs and report JSON files.
2. Re-apply affected Terraform stacks (ACP source, Core Cloud destination/report, DataSync module).
4. Re-run the failed execution and validate results.
5. Only if issues persist, use a full re-sync from scratch (last-resort) with overwrite behavior by setting task options:
	- `transfer_mode = "ALL"`
	- `overwrite_mode = "ALWAYS"`
	- `preserve_deleted_files = "PRESERVE"` (DataSync rejects `REMOVE` with `transfer_mode = "ALL"`, and the module checks this)
	- `verify_mode = "ONLY_FILES_TRANSFERRED"` (`POINT_IN_TIME_CONSISTENT` is not allowed with `ALL` or with an Enhanced mode task)
6. Optional hard reset of destination scope: clear destination prefix/bucket before rerun only if you need a clean target state.
7. Run a new full execution, then re-run cutover delta sync and validation steps.

Success Criteria:

- root cause is fixed and applied
- standard rerun path attempted first
- recovery full sync reaches `SUCCESS`
- cutover delta sync reaches `SUCCESS`
- logs and report JSON files are reviewed and accepted
