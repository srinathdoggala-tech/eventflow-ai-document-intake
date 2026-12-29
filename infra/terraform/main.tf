# Pre-created CloudWatch log groups keep retention, encryption, and least-privilege IAM explicit.

resource "aws_cloudwatch_log_group" "api" {
  name              = local.api_log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = local.worker_log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_group" "apigw" {
  name              = local.apigw_log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
}

module "ecr" {
  count  = var.create_ecr_repository ? 1 : 0
  source = "./modules/ecr"

  name        = local.name_prefix
  kms_key_arn = var.kms_key_arn
}

module "dynamodb" {
  source = "./modules/dynamodb"

  table_name          = local.jobs_table_name
  kms_key_arn         = var.kms_key_arn
  enable_pitr         = var.enable_pitr
  deletion_protection = var.deletion_protection
}

module "storage" {
  source = "./modules/storage"

  documents_bucket_name                = local.documents_bucket_name
  results_bucket_name                  = local.results_bucket_name
  kms_key_arn                          = var.kms_key_arn
  force_destroy                        = var.s3_force_destroy
  documents_noncurrent_expiration_days = var.documents_noncurrent_expiration_days
  results_noncurrent_expiration_days   = var.results_noncurrent_expiration_days
  documents_retention_days             = var.documents_retention_days
  results_retention_days               = var.results_retention_days
}

# Pass deterministic bucket ARN to break any dependency cycle with aws_s3_bucket_notification.
module "queues" {
  source = "./modules/queues"

  processing_queue_name      = local.processing_queue_name
  dead_letter_queue_name     = local.dlq_name
  visibility_timeout_seconds = var.visibility_timeout_seconds
  max_receive_count          = var.max_receive_count
  documents_bucket_arn       = "arn:aws:s3:::${local.documents_bucket_name}"
  account_id                 = data.aws_caller_identity.current.account_id
  kms_key_arn                = var.kms_key_arn
}

# Native S3 ObjectCreated -> SQS trigger. S3 validates the queue policy synchronously on apply.
resource "aws_s3_bucket_notification" "documents_to_sqs" {
  bucket = module.storage.documents_bucket_id

  queue {
    queue_arn     = module.queues.processing_queue_arn
    events        = ["s3:ObjectCreated:*"]
    filter_prefix = "uploads/"
  }

  depends_on = [module.queues]
}

module "iam" {
  source = "./modules/iam"

  name_prefix          = local.name_prefix
  account_id           = data.aws_caller_identity.current.account_id
  jobs_table_arn       = module.dynamodb.table_arn
  documents_bucket_arn = module.storage.documents_bucket_arn
  results_bucket_arn   = module.storage.results_bucket_arn
  processing_queue_arn = module.queues.processing_queue_arn
  api_log_group_arn    = aws_cloudwatch_log_group.api.arn
  worker_log_group_arn = aws_cloudwatch_log_group.worker.arn
  kms_key_arn          = var.kms_key_arn
}

module "compute" {
  source = "./modules/compute"

  name_prefix                 = local.name_prefix
  aws_region                  = var.aws_region
  lambda_architecture         = var.lambda_architecture
  api_image_uri               = local.effective_api_image_uri
  worker_image_uri            = local.effective_worker_image_uri
  api_role_arn                = module.iam.api_role_arn
  worker_role_arn             = module.iam.worker_role_arn
  api_log_group_name          = aws_cloudwatch_log_group.api.name
  worker_log_group_name       = aws_cloudwatch_log_group.worker.name
  jobs_table_name             = module.dynamodb.table_name
  documents_bucket_name       = module.storage.documents_bucket_id
  results_bucket_name         = module.storage.results_bucket_id
  processing_queue_name       = module.queues.processing_queue_name
  processing_queue_arn        = module.queues.processing_queue_arn
  dead_letter_queue_name      = module.queues.dead_letter_queue_name
  log_level                   = var.log_level
  api_keys_json               = var.api_keys_json
  requests_per_minute         = var.requests_per_minute
  documents_per_day           = var.documents_per_day
  max_document_bytes          = var.max_document_bytes
  max_pages                   = var.max_pages
  max_extracted_chars         = var.max_extracted_chars
  max_chunks                  = var.max_chunks
  parser_timeout_seconds      = var.parser_timeout_seconds
  parser_memory_bytes         = var.parser_memory_bytes
  lease_seconds               = var.lease_seconds
  visibility_timeout_seconds  = var.visibility_timeout_seconds
  max_receive_count           = var.max_receive_count
  max_attempts                = var.max_attempts
  upload_url_ttl_seconds      = var.upload_url_ttl_seconds
  result_url_ttl_seconds      = var.result_url_ttl_seconds
  api_memory_mb               = var.api_memory_mb
  api_timeout_seconds         = var.api_timeout_seconds
  worker_memory_mb            = var.worker_memory_mb
  worker_timeout_seconds      = var.worker_timeout_seconds
  worker_ephemeral_storage_mb = var.worker_ephemeral_storage_mb
  worker_batch_size           = var.worker_batch_size
  worker_batch_window_seconds = var.worker_batch_window_seconds
  worker_max_concurrency      = var.worker_max_concurrency
}

module "api_gateway" {
  source = "./modules/api_gateway"

  name_prefix             = local.name_prefix
  api_function_name       = module.compute.api_function_name
  api_function_invoke_arn = module.compute.api_function_invoke_arn
  access_log_group_arn    = aws_cloudwatch_log_group.apigw.arn
  throttle_burst_limit    = var.api_throttle_burst_limit
  throttle_rate_limit     = var.api_throttle_rate_limit
}

module "monitoring" {
  source = "./modules/monitoring"

  name_prefix                 = local.name_prefix
  aws_region                  = var.aws_region
  api_id                      = module.api_gateway.api_id
  api_stage_name              = module.api_gateway.stage_name
  api_function_name           = module.compute.api_function_name
  worker_function_name        = module.compute.worker_function_name
  processing_queue_name       = module.queues.processing_queue_name
  dead_letter_queue_name      = module.queues.dead_letter_queue_name
  jobs_table_name             = module.dynamodb.table_name
  kms_key_arn                 = var.kms_key_arn
  alarm_email                 = var.alarm_email
  queue_age_alarm_seconds     = var.queue_age_alarm_seconds
  jobs_failed_alarm_threshold = var.jobs_failed_alarm_threshold
}
