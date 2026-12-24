locals {
  name_max_length = 64

  source_bucket_arn      = "arn:aws:s3:::${var.source_bucket_name}"
  destination_bucket_arn = "arn:aws:s3:::${var.destination_bucket_name}"
  report_bucket_arn      = "arn:aws:s3:::${var.report_bucket_name}"

  # Sanitising and truncating bucket names can make two bucket pairs the same, and
  # role names are unique in an account, so the default role name ends with a
  # short hash of the full pair. Set datasync_role_name when the name must be
  # known in advance.
  name_base           = "${var.source_bucket_name}-${var.destination_bucket_name}"
  name_pair_hash      = substr(sha1("${var.source_bucket_name}|${var.destination_bucket_name}"), 0, 8)
  name_base_sanitized = replace(local.name_base, "/[^A-Za-z0-9-]/", "-")
  default_role_name   = "${substr(local.name_base_sanitized, 0, local.name_max_length - 9)}-${local.name_pair_hash}"
  datasync_role_name  = var.datasync_role_name != null ? var.datasync_role_name : local.default_role_name

  # The role is created here unless the caller supplies one that already exists.
  create_role       = var.datasync_role_arn == null
  datasync_role_arn = local.create_role ? aws_iam_role.datasync_bucket_access[0].arn : var.datasync_role_arn

  tasks = {
    for task in var.tasks : task.task_name => {
      # The bucket prefix gives way to the task's own name, so tasks stay apart.
      task_name                 = "${substr(local.name_base_sanitized, 0, max(0, local.name_max_length - 1 - length(replace(task.task_name, "/[^A-Za-z0-9-]/", "-"))))}-${replace(task.task_name, "/[^A-Za-z0-9-]/", "-")}"
      task_mode                 = task.task_mode
      schedule_expression       = task.schedule_expression
      schedule_status           = task.schedule_status
      include_filter            = task.include_filter
      exclude_filter            = task.exclude_filter
      verify_mode               = task.verify_mode
      transfer_mode             = task.transfer_mode
      preserve_deleted_files    = task.preserve_deleted_files
      overwrite_mode            = task.overwrite_mode
      task_queueing             = task.task_queueing
      log_level                 = task.log_level
      bytes_per_second          = task.bytes_per_second
      object_tags               = task.object_tags
      report_level              = task.report_level
      report_object_version_ids = task.report_object_version_ids
    }
  }

  log_group_name                      = "/aws/datasync"
  task_log_group_arn                  = "arn:aws:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_name}:*"
  task_log_group_arn_base             = trimsuffix(local.task_log_group_arn, ":*")
  report_subdirectory_trimmed         = trim(var.report_subdirectory, "/")
  report_subdirectory_api             = local.report_subdirectory_trimmed == "" ? "/" : "${local.report_subdirectory_trimmed}/"
  destination_bucket_resource_account = var.destination_bucket_account_id
  report_bucket_resource_account      = var.report_bucket_account_id
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_iam_policy_document" "datasync_assume_role" {
  statement {
    sid    = "AllowDataSyncAssumeRole"
    effect = "Allow"
    actions = [
      "sts:AssumeRole",
      "sts:TagSession",
    ]

    principals {
      type        = "Service"
      identifiers = ["datasync.amazonaws.com"]
    }

    # Only this account's DataSync resources may use the role.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:datasync:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}

data "aws_iam_policy_document" "datasync_s3_access" {
  statement {
    sid    = "SourceBucketRead"
    effect = "Allow"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [local.source_bucket_arn]
  }

  statement {
    sid    = "SourceObjectRead"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectTagging",
      "s3:GetObjectVersion",
      "s3:GetObjectVersionTagging",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${local.source_bucket_arn}/*"]
  }

  statement {
    sid    = "DestinationBucketRead"
    effect = "Allow"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [local.destination_bucket_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.destination_bucket_resource_account]
    }
  }

  statement {
    sid    = "DestinationObjectWrite"
    effect = "Allow"
    actions = [
      "s3:AbortMultipartUpload",
      "s3:DeleteObject",
      "s3:GetObject",
      "s3:GetObjectTagging",
      "s3:GetObjectVersion",
      "s3:GetObjectVersionTagging",
      "s3:ListMultipartUploadParts",
      "s3:PutObject",
      "s3:PutObjectTagging",
    ]
    resources = ["${local.destination_bucket_arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.destination_bucket_resource_account]
    }
  }

  statement {
    sid    = "TaskCloudWatchLogging"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [
      local.task_log_group_arn_base,
      "${local.task_log_group_arn_base}:*",
    ]
  }

  statement {
    sid    = "ReportBucketRead"
    effect = "Allow"
    actions = [
      "s3:GetBucketLocation",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [local.report_bucket_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.report_bucket_resource_account]
    }
  }

  statement {
    sid    = "ReportObjectWrite"
    effect = "Allow"
    actions = [
      "s3:AbortMultipartUpload",
      "s3:GetObject",
      "s3:ListMultipartUploadParts",
      "s3:PutObject",
      "s3:PutObjectTagging",
    ]
    resources = ["${local.report_bucket_arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [local.report_bucket_resource_account]
    }
  }

  dynamic "statement" {
    for_each = length(var.datasync_kms_key_arns) > 0 ? [1] : []

    content {
      sid    = "DataSyncKMSAccess"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:Encrypt",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncrypt*",
      ]
      resources = var.datasync_kms_key_arns
    }
  }
}

data "aws_iam_policy_document" "datasync_logs_resource_policy" {
  statement {
    sid    = "AllowDataSyncToWriteLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${local.task_log_group_arn_base}:*"]

    principals {
      type        = "Service"
      identifiers = ["datasync.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values = [
        "arn:aws:datasync:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task/*",
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "datasync_bucket_access" {
  count = local.create_role ? 1 : 0

  name                 = local.datasync_role_name
  path                 = "/service-role/"
  assume_role_policy   = data.aws_iam_policy_document.datasync_assume_role.json
  permissions_boundary = var.permissions_boundary_arn
  tags                 = var.tags
}

resource "aws_iam_role_policy" "datasync_s3_access" {
  count = local.create_role ? 1 : 0

  name   = local.datasync_role_name
  role   = aws_iam_role.datasync_bucket_access[0].id
  policy = data.aws_iam_policy_document.datasync_s3_access.json
}

resource "time_sleep" "wait_for_iam_propagation" {
  count = local.create_role ? 1 : 0

  depends_on = [
    aws_iam_role.datasync_bucket_access,
    aws_iam_role_policy.datasync_s3_access,
  ]

  create_duration = "20s"
}

resource "aws_cloudwatch_log_resource_policy" "allow_datasync" {
  count           = var.manage_log_resource_policy ? 1 : 0
  policy_name     = local.datasync_role_name
  policy_document = data.aws_iam_policy_document.datasync_logs_resource_policy.json
}

resource "aws_datasync_location_s3" "source" {
  s3_bucket_arn = local.source_bucket_arn
  subdirectory  = var.source_subdirectory

  s3_config {
    bucket_access_role_arn = local.datasync_role_arn
  }

  tags = var.tags

  depends_on = [
    time_sleep.wait_for_iam_propagation,
  ]
}

resource "aws_datasync_location_s3" "destination" {
  s3_bucket_arn    = local.destination_bucket_arn
  subdirectory     = var.destination_subdirectory
  s3_storage_class = var.destination_s3_storage_class

  s3_config {
    bucket_access_role_arn = local.datasync_role_arn
  }

  tags = var.tags

  depends_on = [
    time_sleep.wait_for_iam_propagation,
  ]
}

resource "aws_datasync_task" "this" {
  for_each = local.tasks

  name                     = each.value.task_name
  task_mode                = each.value.task_mode
  source_location_arn      = aws_datasync_location_s3.source.arn
  destination_location_arn = aws_datasync_location_s3.destination.arn
  cloudwatch_log_group_arn = local.task_log_group_arn

  options {
    gid                    = "NONE"
    posix_permissions      = "NONE"
    preserve_devices       = "NONE"
    verify_mode            = each.value.verify_mode
    transfer_mode          = each.value.transfer_mode
    preserve_deleted_files = each.value.preserve_deleted_files
    overwrite_mode         = each.value.overwrite_mode
    task_queueing          = each.value.task_queueing
    object_tags            = each.value.object_tags
    uid                    = "NONE"
    log_level              = each.value.log_level
    bytes_per_second       = each.value.bytes_per_second
  }

  dynamic "schedule" {
    for_each = each.value.schedule_expression == null ? [] : [each.value.schedule_expression]

    content {
      schedule_expression = schedule.value
      status              = each.value.schedule_status
    }
  }

  dynamic "includes" {
    for_each = each.value.include_filter == null ? [] : [each.value.include_filter]

    content {
      filter_type = "SIMPLE_PATTERN"
      value       = includes.value
    }
  }

  dynamic "excludes" {
    for_each = each.value.exclude_filter == null ? [] : [each.value.exclude_filter]

    content {
      filter_type = "SIMPLE_PATTERN"
      value       = excludes.value
    }
  }

  dynamic "task_report_config" {
    for_each = [1]

    content {
      output_type          = "STANDARD"
      report_level         = each.value.report_level
      s3_object_versioning = each.value.report_object_version_ids

      report_overrides {}

      s3_destination {
        s3_bucket_arn          = local.report_bucket_arn
        subdirectory           = local.report_subdirectory_api
        bucket_access_role_arn = local.datasync_role_arn
      }
    }
  }

  tags = var.tags

  depends_on = [
    time_sleep.wait_for_iam_propagation,
    aws_cloudwatch_log_resource_policy.allow_datasync,
  ]
}

# Existing callers keep their state: the role resources gained a count.
moved {
  from = aws_iam_role.datasync_bucket_access
  to   = aws_iam_role.datasync_bucket_access[0]
}

moved {
  from = aws_iam_role_policy.datasync_s3_access
  to   = aws_iam_role_policy.datasync_s3_access[0]
}

moved {
  from = time_sleep.wait_for_iam_propagation
  to   = time_sleep.wait_for_iam_propagation[0]
}
