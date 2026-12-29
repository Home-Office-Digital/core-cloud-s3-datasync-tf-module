# Changelog

All notable changes to this project will be documented in this file. This will provide a record of all notable module updates with each new release. Semantic versioning (https://semver.org/) must be adhered to for all Core Cloud modules.

## [Unreleased]

### Changed

- `transfer_mode`, `preserve_deleted_files`, `overwrite_mode`, `task_queueing` and `log_level` are checked against the values DataSync accepts. Before, a misspelt `transfer_mode` such as `all` passed the module's own checks for `ALL` and failed at apply.

## [1.0.0]

### Added

- Initial release as its own repository. The module was developed in `core-cloud-migration-playbook` (`modules/core-cloud-s3-datasync-tf-module`), which is internal, so pipelines that clone modules without credentials could not use it.
- DataSync source and destination S3 locations, one task per entry in `tasks`, task reports to S3 and an optional schedule.
- A single IAM role for the source, destination and report locations, with an optional permissions boundary.
- `datasync_role_arn` to use an existing role instead of creating one, for tenants whose deploying role cannot create IAM roles. The role resources have a `count` and `moved` blocks, so callers that already applied the module keep their state.
- Tests for the role creation, the existing-role input and the task option checks.

### Differences from the playbook copy

- `verify_mode` defaults to `ONLY_FILES_TRANSFERRED`. DataSync rejects `POINT_IN_TIME_CONSISTENT` on the default Enhanced mode, so a task with default options could not be created. The module now rejects that and the other invalid combinations before apply: `transfer_mode = "ALL"` with `preserve_deleted_files = "REMOVE"` or `POINT_IN_TIME_CONSISTENT`, and a report bucket that is also the destination with deletion enabled.
- The role trust policy is limited to this account's DataSync resources (`aws:SourceAccount` and `aws:SourceArn`).
- The default role name ends with a hash of the bucket pair, and the generated task name keeps the task's own name when the bucket prefix is truncated. Callers that relied on the old default role name should set `datasync_role_name`. `task_name` is limited to 40 characters.
- `manage_log_resource_policy` defaults to `false`: the policy is account-wide and an account has ten in total.
- `datasync_kms_key_arns` accepts multi-Region key ids (`mrk-`).
- Requires Terraform 1.9 or later (a variable validation reads another variable) and AWS provider 6.0 or later (`aws_region` exposes `region`).
