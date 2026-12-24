# core-cloud-s3-datasync-tf-module

Terraform module for AWS DataSync S3-to-S3 migrations.

## Migration Runbook

- See `MIGRATION_RUNBOOK.md` for the opinionated, end-to-end migration sequence.

This module creates and manages DataSync resources and task configuration. It does not run one-off/manual task executions, but optional task schedules can trigger executions automatically.

This module creates only DataSync resources:
- source S3 location
- destination S3 location
- one or more DataSync tasks
- single IAM role used by both source and destination locations
- task reports to S3
- optional schedule

It does not create S3 bucket policies or KMS grants for bucket access.
KMS access is expected to be handled by key policy statements in the bucket-owning modules.

## Usage

```hcl
module "s3_datasync" {
  source = "git::https://github.com/Home-Office-Digital/core-cloud-s3-datasync-tf-module.git?ref=<commit SHA of the release>" # <release tag>

  source_bucket_name      = "source-bucket"
  destination_bucket_name = "destination-bucket"
  # Optional: pin explicit role name for pre-wire workflows.
  datasync_role_name      = "source-bucket-destination-bucket"
  destination_bucket_account_id = "111122223333"
  datasync_kms_key_arns = [
    "arn:aws:kms:eu-west-2:111122223333:key/11111111-2222-3333-4444-555555555555",
  ]

  tasks = [
    {
      task_name           = "primary"
    },
    {
      task_name       = "subset"
      include_filter  = "/critical/*"
    }
  ]

  report_bucket_name      = "migration-report-bucket"
  report_bucket_account_id = "111122223333"
  report_subdirectory    = "/datasync-reports"

  tags = {
    service = "migration"
  }
}
```

## Notes

- Bucket policy and KMS key policy permissions are managed by the bucket modules, not this module.
- This module creates one shared DataSync IAM role for source, destination, and report writes.
- Set `datasync_role_name` when you need a fixed role ARN known before first apply.
- Set `datasync_role_arn` to use a role that already exists, for example one a bootstrap pipeline creates because the deploying role cannot create IAM roles. The module then creates no role, role policy or wait. The role must trust `datasync.amazonaws.com` and allow reading the source bucket, writing the destination and report buckets, and writing task logs, as the module's own role does.
- Use output `datasync_bucket_access_role_arn` in bucket-owning modules to add KMS key policy permissions for this role.
- `tasks` is required; one DataSync task is created per list entry.
- Task reports are always configured with `STANDARD` output.
- `destination_s3_storage_class` is optional and controls the storage class for objects written to the destination bucket.
- `datasync_kms_key_arns` is optional; when set, the module grants the DataSync role identity-based KMS permissions required for decrypt/encrypt operations.
- The module uses `/aws/datasync` for task logging and does not own that log group resource.
- `tasks[*].schedule_expression` is optional; omit it for manual/on-demand execution only.
- Task executions are run manually outside Terraform (for example from the AWS Console, CLI, or API).
