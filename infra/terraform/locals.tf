locals {
  name_prefix = "${var.project_name}-${var.environment}"

  # S3 bucket names must be globally unique and lowercase (max 63 chars).
  documents_bucket_name = var.documents_bucket_name != null ? var.documents_bucket_name : "${local.name_prefix}-documents-${data.aws_caller_identity.current.account_id}"
  results_bucket_name   = var.results_bucket_name != null ? var.results_bucket_name : "${local.name_prefix}-results-${data.aws_caller_identity.current.account_id}"

  jobs_table_name       = "${local.name_prefix}-jobs"
  processing_queue_name = "${local.name_prefix}-processing"
  dlq_name              = "${local.name_prefix}-processing-dlq"

  api_function_name    = "${local.name_prefix}-api"
  worker_function_name = "${local.name_prefix}-worker"

  api_log_group_name        = "/aws/lambda/${local.api_function_name}"
  worker_log_group_name     = "/aws/lambda/${local.worker_function_name}"
  apigw_log_group_name      = "/aws/apigateway/${local.name_prefix}"

  effective_api_image_uri    = var.api_image_uri != null ? var.api_image_uri : "${module.ecr[0].repository_url}:${var.image_tag}"
  effective_worker_image_uri = var.worker_image_uri != null ? var.worker_image_uri : "${module.ecr[0].repository_url}:${var.image_tag}"

  common_tags = merge(
    {
      Project     = "EventFlow AI"
      Repository  = "eventflow-ai-document-intake"
      Environment = var.environment
      ManagedBy   = "terraform"
    },
    var.extra_tags,
  )
}
