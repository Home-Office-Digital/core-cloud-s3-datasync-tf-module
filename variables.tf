variable "tasks" {
  description = "List of task definitions. One DataSync task is created per entry using the shared IAM role."
  type = list(object({
    task_name                 = string
    task_mode                 = optional(string, "ENHANCED")
    schedule_expression       = optional(string)
    schedule_status           = optional(string, "ENABLED")
    include_filter            = optional(string)
    exclude_filter            = optional(string)
    verify_mode               = optional(string, "POINT_IN_TIME_CONSISTENT")
    transfer_mode             = optional(string, "CHANGED")
    preserve_deleted_files    = optional(string, "REMOVE")
    overwrite_mode            = optional(string, "ALWAYS")
    task_queueing             = optional(string, "ENABLED")
    object_tags               = optional(string, "PRESERVE")
    log_level                 = optional(string, "TRANSFER")
    bytes_per_second          = optional(number, -1)
    report_level              = optional(string, "SUCCESSES_AND_ERRORS")
    report_object_version_ids = optional(string, "INCLUDE")
  }))

  validation {
    condition = alltrue([
      for task in var.tasks :
      contains(["BASIC", "ENHANCED"], task.task_mode)
    ])
    error_message = "tasks[*].task_mode must be BASIC or ENHANCED."
  }

  validation {
    condition = alltrue([
      for task in var.tasks :
      contains(["ENABLED", "DISABLED"], task.schedule_status)
    ])
    error_message = "tasks[*].schedule_status must be ENABLED or DISABLED."
  }

  validation {
    condition = alltrue([
      for task in var.tasks :
      contains(["PRESERVE", "NONE"], task.object_tags)
    ])
    error_message = "tasks[*].object_tags must be PRESERVE or NONE."
  }

  validation {
    condition = alltrue([
      for task in var.tasks :
      contains(["ERRORS_ONLY", "SUCCESSES_AND_ERRORS"], task.report_level)
    ])
    error_message = "tasks[*].report_level must be ERRORS_ONLY or SUCCESSES_AND_ERRORS."
  }

  validation {
    condition = alltrue([
      for task in var.tasks :
      contains(["NONE", "INCLUDE"], task.report_object_version_ids)
    ])
    error_message = "tasks[*].report_object_version_ids must be NONE or INCLUDE."
  }

  validation {
    condition = length(distinct([
      for task in var.tasks : task.task_name
    ])) == length(var.tasks)
    error_message = "tasks[*].task_name values must be unique."
  }

}

variable "source_bucket_name" {
  description = "Source S3 bucket name"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.source_bucket_name))
    error_message = "source_bucket_name must be a valid S3 bucket name (3-63 chars, lowercase letters, numbers, dots, hyphens)."
  }
}

variable "destination_bucket_name" {
  description = "Destination S3 bucket name"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.destination_bucket_name))
    error_message = "destination_bucket_name must be a valid S3 bucket name (3-63 chars, lowercase letters, numbers, dots, hyphens)."
  }

  validation {
    condition     = var.destination_bucket_name != var.source_bucket_name
    error_message = "destination_bucket_name must differ from source_bucket_name."
  }
}

variable "destination_bucket_account_id" {
  description = "AWS account ID that owns destination_bucket_name. Required and used in aws:ResourceAccount conditions."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.destination_bucket_account_id))
    error_message = "destination_bucket_account_id must be a 12-digit AWS account ID."
  }
}

variable "source_subdirectory" {
  description = "Source subdirectory path for DataSync location"
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.source_subdirectory, "/")
    error_message = "source_subdirectory must start with '/'."
  }
}

variable "destination_subdirectory" {
  description = "Destination subdirectory path for DataSync location"
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.destination_subdirectory, "/")
    error_message = "destination_subdirectory must start with '/'."
  }
}

variable "destination_s3_storage_class" {
  description = "Optional S3 storage class for objects written by DataSync to the destination location (for example STANDARD, STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER, DEEP_ARCHIVE)."
  type        = string
  default     = null

  validation {
    # Use a ternary (which short-circuits) rather than `null || contains(...)`:
    # `contains(list, null)` raises a hard "argument must not be null" error
    # because both operands of `||` are evaluated before the OR is applied.
    condition = var.destination_s3_storage_class == null ? true : contains([
      "STANDARD",
      "STANDARD_IA",
      "ONEZONE_IA",
      "INTELLIGENT_TIERING",
      "GLACIER",
      "DEEP_ARCHIVE",
    ], var.destination_s3_storage_class)
    error_message = "destination_s3_storage_class must be one of STANDARD, STANDARD_IA, ONEZONE_IA, INTELLIGENT_TIERING, GLACIER, or DEEP_ARCHIVE."
  }
}

variable "datasync_kms_key_arns" {
  description = "Optional list of KMS key ARNs the DataSync role can use for source decrypt and destination/report encrypt operations."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for arn in var.datasync_kms_key_arns :
      can(regex("^arn:aws:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Fa-f0-9-]+$", arn))
    ])
    error_message = "datasync_kms_key_arns must contain valid KMS key ARNs in the format arn:aws:kms:<region>:<account-id>:key/<key-id>."
  }
}

variable "report_bucket_name" {
  description = "S3 bucket name for DataSync task reports."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.report_bucket_name))
    error_message = "report_bucket_name must be a valid S3 bucket name (3-63 chars, lowercase letters, numbers, dots, hyphens)."
  }
}

variable "report_bucket_account_id" {
  description = "AWS account ID that owns report_bucket_name."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.report_bucket_account_id))
    error_message = "report_bucket_account_id must be a 12-digit AWS account ID."
  }
}

variable "report_subdirectory" {
  description = "Optional report prefix inside report_bucket_name"
  type        = string
  default     = "/datasync-reports"

  validation {
    condition     = startswith(var.report_subdirectory, "/")
    error_message = "report_subdirectory must start with '/'."
  }
}

variable "tags" {
  description = "Tags applied to DataSync resources"
  type        = map(string)
  default     = {}
}

variable "datasync_role_name" {
  description = "Optional explicit IAM role name for the DataSync bucket access role. Set this to pre-wire an exact role ARN in bucket/KMS policies. If null, the module derives a deterministic name from source and destination bucket names."
  type        = string
  default     = null

  validation {
    condition = var.datasync_role_name == null || (
      can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.datasync_role_name))
    )
    error_message = "datasync_role_name must be null or a valid IAM role name up to 64 characters (allowed: letters, numbers, +=,.@_-)."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM permissions boundary ARN to attach to the DataSync role. Required in accounts whose tenant boundary denies iam:CreateRole unless the new role carries the boundary."
  type        = string
  default     = null
}

variable "manage_log_resource_policy" {
  description = "Whether the module creates the account-level CloudWatch Logs resource policy that lets DataSync deliver task logs. Set to false where the deploy principal lacks logs:PutResourcePolicy (the policy must then be provisioned out-of-band)."
  type        = bool
  default     = true
}

variable "datasync_role_arn" {
  description = "ARN of an existing IAM role for DataSync to use for the source, destination and report locations. When set, the module creates no role, role policy or wait, and permissions_boundary_arn and datasync_kms_key_arns have no effect. datasync_role_name still controls the CloudWatch Logs resource policy name when manage_log_resource_policy is true. The role must be assumable by datasync.amazonaws.com and allow what the module's own role would: read the source bucket, write the destination and report buckets, and write task logs."
  type        = string
  default     = null

  validation {
    condition     = var.datasync_role_arn == null || can(regex("^arn:aws:iam::[0-9]{12}:role/.+", var.datasync_role_arn))
    error_message = "datasync_role_arn must be null or an IAM role ARN (arn:aws:iam::<account-id>:role/<path>/<name>)."
  }
}
