variable "name_prefix" {
  description = "Prefix for Lambda function names."
  type        = string
}

variable "aws_region" {
  description = "AWS region passed as KF_AWS_REGION."
  type        = string
}

variable "lambda_architecture" {
  description = "CPU architecture (arm64 or x86_64)."
  type        = string
}

variable "api_image_uri" {
  description = "Container image URI for the API Lambda."
  type        = string
}

variable "worker_image_uri" {
  description = "Container image URI for the Worker Lambda."
  type        = string
}

variable "api_role_arn" {
  description = "Least-privilege IAM role ARN for the API Lambda."
  type        = string
}

variable "worker_role_arn" {
  description = "Least-privilege IAM role ARN for the Worker Lambda."
  type        = string
}

variable "api_log_group_name" {
  description = "CloudWatch log group name for the API Lambda."
  type        = string
}

variable "worker_log_group_name" {
  description = "CloudWatch log group name for the Worker Lambda."
  type        = string
}

variable "jobs_table_name" {
  description = "DynamoDB jobs table name."
  type        = string
}

variable "documents_bucket_name" {
  description = "S3 documents bucket name."
  type        = string
}

variable "results_bucket_name" {
  description = "S3 results bucket name."
  type        = string
}

variable "processing_queue_name" {
  description = "SQS processing queue name."
  type        = string
}

variable "processing_queue_arn" {
  description = "SQS processing queue ARN for the event source mapping."
  type        = string
}

variable "dead_letter_queue_name" {
  description = "SQS dead-letter queue name."
  type        = string
}

variable "log_level" {
  type = string
}

variable "api_keys_json" {
  type      = string
  sensitive = true
}

variable "requests_per_minute" {
  type = number
}

variable "documents_per_day" {
  type = number
}

variable "max_document_bytes" {
  type = number
}

variable "max_pages" {
  type = number
}

variable "max_extracted_chars" {
  type = number
}

variable "max_chunks" {
  type = number
}

variable "parser_timeout_seconds" {
  type = number
}

variable "parser_memory_bytes" {
  type = number
}

variable "lease_seconds" {
  type = number
}

variable "visibility_timeout_seconds" {
  type = number
}

variable "max_receive_count" {
  type = number
}

variable "max_attempts" {
  type = number
}

variable "upload_url_ttl_seconds" {
  type = number
}

variable "result_url_ttl_seconds" {
  type = number
}

variable "api_memory_mb" {
  type = number
}

variable "api_timeout_seconds" {
  type = number
}

variable "worker_memory_mb" {
  type = number
}

variable "worker_timeout_seconds" {
  type = number
}

variable "worker_ephemeral_storage_mb" {
  type = number
}

variable "worker_batch_size" {
  type = number
}

variable "worker_batch_window_seconds" {
  type = number
}

variable "worker_max_concurrency" {
  type = number
}

locals {
  # Shared AWS runtime env vars; no KF_*_ENDPOINT_URL overrides are ever set in AWS.
  shared_env = {
    KF_ENVIRONMENT                = "aws"
    KF_AWS_REGION                 = var.aws_region
    KF_LOG_LEVEL                  = var.log_level
    KF_JOBS_TABLE                 = var.jobs_table_name
    KF_DOCUMENTS_BUCKET           = var.documents_bucket_name
    KF_RESULTS_BUCKET             = var.results_bucket_name
    KF_PROCESSING_QUEUE           = var.processing_queue_name
    KF_DEAD_LETTER_QUEUE          = var.dead_letter_queue_name
    KF_MAX_DOCUMENT_BYTES         = tostring(var.max_document_bytes)
    KF_MAX_PAGES                  = tostring(var.max_pages)
    KF_MAX_EXTRACTED_CHARS        = tostring(var.max_extracted_chars)
    KF_MAX_CHUNKS                 = tostring(var.max_chunks)
    KF_PARSER_TIMEOUT_SECONDS     = tostring(var.parser_timeout_seconds)
    KF_PARSER_MEMORY_BYTES        = tostring(var.parser_memory_bytes)
    KF_LEASE_SECONDS              = tostring(var.lease_seconds)
    KF_VISIBILITY_TIMEOUT_SECONDS = tostring(var.visibility_timeout_seconds)
    KF_MAX_RECEIVE_COUNT          = tostring(var.max_receive_count)
    KF_MAX_ATTEMPTS               = tostring(var.max_attempts)
    KF_UPLOAD_URL_TTL_SECONDS     = tostring(var.upload_url_ttl_seconds)
    KF_RESULT_URL_TTL_SECONDS     = tostring(var.result_url_ttl_seconds)
  }

  api_env = merge(local.shared_env, {
    KF_API_KEYS            = var.api_keys_json
    KF_REQUESTS_PER_MINUTE = tostring(var.requests_per_minute)
    KF_DOCUMENTS_PER_DAY   = tostring(var.documents_per_day)
  })
}

resource "aws_lambda_function" "api" {
  function_name = "${var.name_prefix}-api"
  role          = var.api_role_arn
  package_type  = "Image"
  image_uri     = var.api_image_uri
  architectures = [var.lambda_architecture]
  memory_size   = var.api_memory_mb
  timeout       = var.api_timeout_seconds

  image_config {
    command = ["knowledgeflow.aws.api.handler"]
  }

  # Keep Text format so JsonFormatter lines reach CloudWatch Logs unmodified for EMF extraction.
  logging_config {
    log_group  = var.api_log_group_name
    log_format = "Text"
  }

  environment {
    variables = local.api_env
  }
}

resource "aws_lambda_function" "worker" {
  function_name = "${var.name_prefix}-worker"
  role          = var.worker_role_arn
  package_type  = "Image"
  image_uri     = var.worker_image_uri
  architectures = [var.lambda_architecture]
  memory_size   = var.worker_memory_mb
  timeout       = var.worker_timeout_seconds

  image_config {
    command = ["knowledgeflow.aws.worker.handler"]
  }

  ephemeral_storage {
    size = var.worker_ephemeral_storage_mb
  }

  # Keep Text format so JsonFormatter lines reach CloudWatch Logs unmodified for EMF extraction.
  logging_config {
    log_group  = var.worker_log_group_name
    log_format = "Text"
  }

  # Least privilege: Worker never receives KF_API_KEYS.
  environment {
    variables = local.shared_env
  }

  lifecycle {
    precondition {
      condition     = var.parser_timeout_seconds < var.lease_seconds && var.lease_seconds < var.visibility_timeout_seconds
      error_message = "Must satisfy parser_timeout_seconds < lease_seconds < visibility_timeout_seconds (see config.py)."
    }

    precondition {
      condition     = var.worker_timeout_seconds > var.parser_timeout_seconds
      error_message = "worker_timeout_seconds must exceed parser_timeout_seconds so the parser child exits cleanly."
    }

    precondition {
      condition     = var.visibility_timeout_seconds >= 6 * var.worker_timeout_seconds
      error_message = "AWS recommends SQS visibility_timeout_seconds >= 6 * worker_timeout_seconds."
    }

    precondition {
      condition     = var.worker_memory_mb >= ceil(var.parser_memory_bytes / 1048576) + 512
      error_message = "worker_memory_mb must exceed parser_memory_bytes (MiB) by at least 512 MB for worker overhead."
    }
  }
}

resource "aws_lambda_event_source_mapping" "worker" {
  event_source_arn                   = var.processing_queue_arn
  function_name                      = aws_lambda_function.worker.arn
  batch_size                         = var.worker_batch_size
  maximum_batching_window_in_seconds = var.worker_batch_window_seconds
  function_response_types            = ["ReportBatchItemFailures"]

  scaling_config {
    maximum_concurrency = var.worker_max_concurrency
  }
}

output "api_function_name" {
  value = aws_lambda_function.api.function_name
}

output "api_function_arn" {
  value = aws_lambda_function.api.arn
}

output "api_function_invoke_arn" {
  value = aws_lambda_function.api.invoke_arn
}

output "worker_function_name" {
  value = aws_lambda_function.worker.function_name
}

output "worker_function_arn" {
  value = aws_lambda_function.worker.arn
}
