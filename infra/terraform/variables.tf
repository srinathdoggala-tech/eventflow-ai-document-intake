variable "project_name" {
  description = "Short lowercase prefix used for AWS resource names."
  type        = string
  default     = "eventflow-ai"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,28}$", var.project_name))
    error_message = "project_name must be lowercase alphanumeric with hyphens, 2-29 characters."
  }
}

variable "environment" {
  description = "Deployment environment name (e.g., dev, staging, prod)."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,15}$", var.environment))
    error_message = "environment must be lowercase alphanumeric with hyphens, 1-16 characters."
  }
}

variable "aws_region" {
  description = "Target AWS region."
  type        = string
  default     = "ap-southeast-2"
}

variable "documents_bucket_name" {
  description = "Optional explicit S3 bucket name for uploaded source documents. Defaults to <prefix>-documents-<account_id>."
  type        = string
  default     = null
}

variable "results_bucket_name" {
  description = "Optional explicit S3 bucket name for processed JSON results. Defaults to <prefix>-results-<account_id>."
  type        = string
  default     = null
}

variable "create_ecr_repository" {
  description = "Create a private ECR repository for the Lambda container image."
  type        = bool
  default     = true
}

variable "api_image_uri" {
  description = "Explicit container image URI (prefer immutable @sha256 digest) for the API Lambda. Required if create_ecr_repository is false."
  type        = string
  default     = null
}

variable "worker_image_uri" {
  description = "Explicit container image URI (prefer immutable @sha256 digest) for the Worker Lambda. Required if create_ecr_repository is false."
  type        = string
  default     = null
}

variable "image_tag" {
  description = "Image tag used when api_image_uri / worker_image_uri are not explicitly provided."
  type        = string
  default     = "latest"
}

variable "lambda_architecture" {
  description = "CPU architecture for both Lambda functions (arm64 or x86_64). Must match the pushed container image."
  type        = string
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "x86_64"], var.lambda_architecture)
    error_message = "lambda_architecture must be either arm64 or x86_64."
  }
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN for DynamoDB, S3, SQS, ECR, and CloudWatch Logs encryption. If null, AWS-managed encryption is used."
  type        = string
  default     = null
}

variable "enable_pitr" {
  description = "Enable DynamoDB point-in-time recovery."
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Enable DynamoDB deletion protection (set false before tearing down non-prod stacks)."
  type        = bool
  default     = true
}

variable "s3_force_destroy" {
  description = "Allow Terraform to delete non-empty S3 buckets on destroy. Keep false for production."
  type        = bool
  default     = false
}

variable "documents_noncurrent_expiration_days" {
  description = "Expire superseded document object versions after this many days."
  type        = number
  default     = 7

  validation {
    condition     = var.documents_noncurrent_expiration_days >= 1
    error_message = "documents_noncurrent_expiration_days must be at least 1."
  }
}

variable "results_noncurrent_expiration_days" {
  description = "Expire superseded result object versions after this many days."
  type        = number
  default     = 30

  validation {
    condition     = var.results_noncurrent_expiration_days >= 1
    error_message = "results_noncurrent_expiration_days must be at least 1."
  }
}

variable "documents_retention_days" {
  description = "Optional current-object retention for uploads/ in days. Null keeps source documents until explicitly deleted."
  type        = number
  default     = null

  validation {
    condition     = var.documents_retention_days == null || try(var.documents_retention_days >= 1, false)
    error_message = "documents_retention_days must be null or at least 1."
  }
}

variable "results_retention_days" {
  description = "Optional current-object retention for results/ in days. Null keeps processed results until explicitly deleted."
  type        = number
  default     = null

  validation {
    condition     = var.results_retention_days == null || try(var.results_retention_days >= 1, false)
    error_message = "results_retention_days must be null or at least 1."
  }
}

variable "log_level" {
  description = "Application log level (must stay INFO or lower for CloudWatch EMF metrics)."
  type        = string
  default     = "INFO"

  validation {
    condition     = contains(["DEBUG", "INFO", "WARNING", "ERROR"], var.log_level)
    error_message = "log_level must be DEBUG, INFO, WARNING, or ERROR."
  }
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention in days."
  type        = number
  default     = 30
}

variable "api_keys_json" {
  description = "JSON array of SHA-256 hashed API key entries for KF_API_KEYS. Never supply plaintext keys. Respect Lambda's 4 KB env-var limit."
  type        = string
  default     = "[]"
  sensitive   = true

  validation {
    condition     = can(tolist(jsondecode(var.api_keys_json)))
    error_message = "api_keys_json must be a valid JSON array."
  }
}

variable "requests_per_minute" {
  description = "Per-client API request rate limit per minute."
  type        = number
  default     = 300
}

variable "documents_per_day" {
  description = "Per-client new document quota per UTC day."
  type        = number
  default     = 1000
}

variable "max_document_bytes" {
  description = "Maximum uploaded document size in bytes."
  type        = number
  default     = 26214400 # 25 MiB
}

variable "max_pages" {
  description = "Maximum number of PDF pages accepted per document."
  type        = number
  default     = 2000
}

variable "max_extracted_chars" {
  description = "Maximum extracted text length in Unicode characters."
  type        = number
  default     = 10000000
}

variable "max_chunks" {
  description = "Maximum output chunks per document."
  type        = number
  default     = 50000
}

variable "parser_timeout_seconds" {
  description = "Child PDF parser timeout in seconds (must be < worker_timeout_seconds and < lease_seconds)."
  type        = number
  default     = 120
}

variable "parser_memory_bytes" {
  description = "Child PDF parser address-space limit in bytes (must be >= 256 MiB)."
  type        = number
  default     = 1073741824 # 1 GiB

  validation {
    condition     = var.parser_memory_bytes >= 268435456
    error_message = "parser_memory_bytes must be at least 268435456 (256 MiB)."
  }
}

variable "lease_seconds" {
  description = "Worker DynamoDB fencing lease duration in seconds (must satisfy parser_timeout < lease < visibility_timeout)."
  type        = number
  default     = 180
}

variable "visibility_timeout_seconds" {
  description = "SQS processing queue visibility timeout in seconds (AWS recommends >= 6x worker Lambda timeout)."
  type        = number
  default     = 900

  validation {
    condition     = var.visibility_timeout_seconds <= 43200
    error_message = "visibility_timeout_seconds must not exceed SQS maximum of 43200 seconds."
  }
}

variable "max_receive_count" {
  description = "Number of SQS deliveries before moving a message to the DLQ."
  type        = number
  default     = 4
}

variable "max_attempts" {
  description = "Lifetime processing attempts allowed per job across client retries."
  type        = number
  default     = 10
}

variable "upload_url_ttl_seconds" {
  description = "Presigned POST upload form lifetime in seconds (60-3600)."
  type        = number
  default     = 900
}

variable "result_url_ttl_seconds" {
  description = "Presigned GET result download URL lifetime in seconds (30-3600)."
  type        = number
  default     = 300
}

variable "api_memory_mb" {
  description = "Memory allocated to the API Lambda function (MB)."
  type        = number
  default     = 512
}

variable "api_timeout_seconds" {
  description = "Timeout for the API Lambda function in seconds (API Gateway HTTP API max is 30)."
  type        = number
  default     = 29

  validation {
    condition     = var.api_timeout_seconds >= 3 && var.api_timeout_seconds <= 30
    error_message = "api_timeout_seconds must be between 3 and 30 for HTTP API integrations."
  }
}

variable "worker_memory_mb" {
  description = "Memory allocated to the Worker Lambda function (MB). Must exceed parser_memory_bytes with overhead for Python and boto3."
  type        = number
  default     = 2048
}

variable "worker_timeout_seconds" {
  description = "Timeout for the Worker Lambda function in seconds (must exceed parser_timeout_seconds; visibility timeout should be >= 6x this)."
  type        = number
  default     = 150
}

variable "worker_ephemeral_storage_mb" {
  description = "Lambda /tmp storage for the Worker function (512-10240 MB)."
  type        = number
  default     = 512
}

variable "worker_batch_size" {
  description = "SQS records delivered per Worker Lambda invocation (1-10)."
  type        = number
  default     = 5

  validation {
    condition     = var.worker_batch_size >= 1 && var.worker_batch_size <= 10
    error_message = "worker_batch_size must be between 1 and 10."
  }
}

variable "worker_batch_window_seconds" {
  description = "Maximum SQS batching window in seconds."
  type        = number
  default     = 0
}

variable "worker_max_concurrency" {
  description = "Maximum concurrent Worker Lambda invocations triggered by SQS (AWS minimum is 2)."
  type        = number
  default     = 5

  validation {
    condition     = var.worker_max_concurrency >= 2 && var.worker_max_concurrency <= 1000
    error_message = "worker_max_concurrency must be between 2 and 1000."
  }
}

variable "api_throttle_burst_limit" {
  description = "API Gateway stage throttling burst limit."
  type        = number
  default     = 100
}

variable "api_throttle_rate_limit" {
  description = "API Gateway stage throttling steady-state requests per second."
  type        = number
  default     = 50
}

variable "alarm_email" {
  description = "Optional email address subscribed to the CloudWatch alarms SNS topic. Requires manual confirmation click."
  type        = string
  default     = null
}

variable "queue_age_alarm_seconds" {
  description = "Alarm threshold for SQS ApproximateAgeOfOldestMessage (seconds)."
  type        = number
  default     = 600
}

variable "jobs_failed_alarm_threshold" {
  description = "Alarm threshold for custom EMF JobsFailed metric per 5-minute window."
  type        = number
  default     = 5
}

variable "extra_tags" {
  description = "Additional tags applied to all AWS resources."
  type        = map(string)
  default     = {}
}
