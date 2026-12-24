# Changelog

All notable changes to this project will be documented in this file. This will provide a record of all notable module updates with each new release. Semantic versioning (https://semver.org/) must be adhered to for all Core Cloud modules.

## [1.0.0]

### Added

- Initial release as its own repository. The module was developed in `core-cloud-migration-playbook` (`modules/core-cloud-s3-datasync-tf-module`), which is internal, so pipelines that clone modules without credentials could not use it.
- DataSync source and destination S3 locations, one task per entry in `tasks`, task reports to S3 and an optional schedule.
- A single IAM role for the source, destination and report locations, with an optional permissions boundary.
- `datasync_role_arn` to use an existing role instead of creating one, for tenants whose deploying role cannot create IAM roles. The role resources have a `count` and `moved` blocks, so callers that already applied the module keep their state.
- Tests for the role creation and the existing-role input.
