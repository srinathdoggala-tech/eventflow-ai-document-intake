output "api_endpoint" {
  description = "Base invoke URL of the API Gateway HTTP API."
  value       = module.api_gateway.api_endpoint
}

output "ecr_repository_url" {
  description = "ECR repository URL for building and pushing the Lambda image (null if external images used)."
  value       = var.create_ecr_repository ? module.ecr[0].repository_url : null
}

output "jobs_table_name" {
  description = "DynamoDB jobs table name."
  value       = module.dynamodb.table_name
}

output "jobs_table_arn" {
  description = "DynamoDB jobs table ARN."
  value       = module.dynamodb.table_arn
}

output "documents_bucket_name" {
  description = "Private S3 bucket name for uploaded source documents."
  value       = module.storage.documents_bucket_id
}

output "results_bucket_name" {
  description = "Private S3 bucket name for processed JSON results."
  value       = module.storage.results_bucket_id
}

output "processing_queue_url" {
  description = "SQS processing queue URL."
  value       = module.queues.processing_queue_url
}

output "processing_queue_arn" {
  description = "SQS processing queue ARN."
  value       = module.queues.processing_queue_arn
}

output "dead_letter_queue_url" {
  description = "SQS dead-letter queue URL."
  value       = module.queues.dead_letter_queue_url
}

output "dead_letter_queue_arn" {
  description = "SQS dead-letter queue ARN."
  value       = module.queues.dead_letter_queue_arn
}

output "api_function_arn" {
  description = "API Lambda function ARN."
  value       = module.compute.api_function_arn
}

output "worker_function_arn" {
  description = "Worker Lambda function ARN."
  value       = module.compute.worker_function_arn
}

output "api_role_arn" {
  description = "Least-privilege IAM role ARN for the API Lambda."
  value       = module.iam.api_role_arn
}

output "worker_role_arn" {
  description = "Least-privilege IAM role ARN for the Worker Lambda."
  value       = module.iam.worker_role_arn
}

output "alarm_topic_arn" {
  description = "SNS topic ARN receiving CloudWatch alarm notifications."
  value       = module.monitoring.alarm_topic_arn
}

output "dashboard_name" {
  description = "CloudWatch dashboard name."
  value       = module.monitoring.dashboard_name
}
