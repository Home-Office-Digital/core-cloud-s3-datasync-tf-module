mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name   = "eu-west-2"
      region = "eu-west-2"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{}"
    }
  }
}

mock_provider "time" {}

variables {
  source_bucket_name            = "example-source"
  destination_bucket_name       = "example-destination"
  destination_bucket_account_id = "123456789012"
  report_bucket_name            = "example-reports"
  report_bucket_account_id      = "123456789012"
  tasks                         = [{ task_name = "primary" }]
}

run "creates_the_role_by_default" {
  command = plan

  assert {
    condition     = length(aws_iam_role.datasync_bucket_access) == 1
    error_message = "With no datasync_role_arn, the module must create its role."
  }
}

run "uses_an_existing_role_without_creating_one" {
  command = plan

  variables {
    datasync_role_arn = "arn:aws:iam::123456789012:role/service-role/example-datasync"
  }

  assert {
    condition     = length(aws_iam_role.datasync_bucket_access) == 0 && length(aws_iam_role_policy.datasync_s3_access) == 0 && length(time_sleep.wait_for_iam_propagation) == 0
    error_message = "With datasync_role_arn set, the module must create no role, policy or wait."
  }
}

run "rejects_a_role_arn_that_is_not_a_role" {
  command = plan

  variables {
    datasync_role_arn = "arn:aws:iam::123456789012:user/example"
  }

  expect_failures = [var.datasync_role_arn]
}

run "rejects_point_in_time_verification_in_enhanced_mode" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", verify_mode = "POINT_IN_TIME_CONSISTENT" }]
  }

  expect_failures = [var.tasks]
}

run "accepts_point_in_time_verification_in_basic_mode" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", task_mode = "BASIC", verify_mode = "POINT_IN_TIME_CONSISTENT" }]
  }
}

run "rejects_all_transfer_mode_that_deletes_files" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", transfer_mode = "ALL" }]
  }

  expect_failures = [var.tasks]
}

run "accepts_all_transfer_mode_that_preserves_files" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", transfer_mode = "ALL", preserve_deleted_files = "PRESERVE" }]
  }
}

run "rejects_deleting_task_when_report_bucket_is_the_destination" {
  command = plan

  variables {
    report_bucket_name = "example-destination"
  }

  expect_failures = [var.tasks]
}

run "accepts_multi_region_kms_key" {
  command = plan

  variables {
    datasync_kms_key_arns = ["arn:aws:kms:eu-west-2:123456789012:key/mrk-1234abcd12ab34cd56ef1234567890ab"]
  }
}

run "generated_names_fit_and_keep_what_tells_them_apart" {
  command = plan

  variables {
    source_bucket_name      = "long-source-bucket-name-that-fills-most-of-the-allowed-length-x"
    destination_bucket_name = "long-destination-bucket-name-that-fills-the-rest-of-the-length"
    tasks = [
      { task_name = "primary-initial-full-sync" },
      { task_name = "primary-final-delta-sync" },
    ]
  }

  assert {
    condition     = length(local.default_role_name) <= 64 && endswith(local.default_role_name, local.name_pair_hash)
    error_message = "The default role name must fit in 64 characters and end with the bucket pair hash."
  }

  assert {
    condition     = alltrue([for t in local.tasks : length(t.task_name) <= 64]) && length(distinct([for t in local.tasks : t.task_name])) == 2
    error_message = "Generated task names must fit in 64 characters and stay distinct."
  }
}

run "rejects_task_names_that_collide_once_normalised" {
  command = plan

  variables {
    tasks = [{ task_name = "initial_sync" }, { task_name = "initial-sync" }]
  }

  expect_failures = [var.tasks]
}

run "rejects_report_bucket_that_is_the_source" {
  command = plan

  variables {
    report_bucket_name = "example-source"
  }

  expect_failures = [var.report_bucket_name]
}

run "rejects_a_misspelt_transfer_mode_that_would_skip_the_all_checks" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", transfer_mode = "all" }]
  }

  expect_failures = [var.tasks]
}

run "rejects_unknown_preserve_deleted_files_value" {
  command = plan

  variables {
    tasks = [{ task_name = "primary", preserve_deleted_files = "KEEP" }]
  }

  expect_failures = [var.tasks]
}
