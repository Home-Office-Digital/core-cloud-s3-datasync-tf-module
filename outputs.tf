output "task_arns" {
  description = "ARNs of all DataSync tasks keyed by task map key"
  value       = { for task_key, task in aws_datasync_task.this : task_key => task.arn }
}

output "source_location_arn" {
  description = "ARN of source DataSync S3 location"
  value       = aws_datasync_location_s3.source.arn
}

output "destination_location_arn" {
  description = "ARN of destination DataSync S3 location"
  value       = aws_datasync_location_s3.destination.arn
}

output "cloudwatch_log_group_arn" {
  description = "CloudWatch log group ARN used by the DataSync task"
  value       = local.task_log_group_arn
}

output "datasync_bucket_access_role_arn" {
  description = "IAM role ARN used by DataSync for both source and destination S3 locations"
  value       = local.datasync_role_arn
}
