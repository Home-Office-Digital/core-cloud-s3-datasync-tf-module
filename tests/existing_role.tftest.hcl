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
