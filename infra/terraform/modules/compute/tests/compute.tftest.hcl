mock_provider "aws" {}

variables {
  name_prefix                 = "eventflow-ai-test"
  aws_region                  = "ap-southeast-2"
  lambda_architecture         = "arm64"
  api_image_uri               = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/eventflow-ai:v0.1.0"
  worker_image_uri            = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/eventflow-ai:v0.1.0"
  api_role_arn                = "arn:aws:iam::123456789012:role/api"
  worker_role_arn             = "arn:aws:iam::123456789012:role/worker"
  api_log_group_name          = "/aws/lambda/eventflow-ai-test-api"
  worker_log_group_name       = "/aws/lambda/eventflow-ai-test-worker"
  jobs_table_name             = "eventflow-ai-test-jobs"
  documents_bucket_name       = "eventflow-ai-test-documents"
  results_bucket_name         = "eventflow-ai-test-results"
  processing_queue_name       = "eventflow-ai-test-processing"
  processing_queue_arn        = "arn:aws:sqs:ap-southeast-2:123456789012:eventflow-ai-test-processing"
  dead_letter_queue_name      = "eventflow-ai-test-processing-dlq"
  log_level                   = "INFO"
  api_keys_json               = "[]"
  requests_per_minute         = 300
  documents_per_day           = 1000
  max_document_bytes          = 26214400
  max_pages                   = 2000
  max_extracted_chars         = 10000000
  max_chunks                  = 50000
  parser_timeout_seconds      = 120
  parser_memory_bytes         = 1073741824
  lease_seconds               = 180
  visibility_timeout_seconds  = 900
  max_receive_count           = 4
  max_attempts                = 10
  upload_url_ttl_seconds      = 900
  result_url_ttl_seconds      = 300
  api_memory_mb               = 512
  api_timeout_seconds         = 29
  worker_memory_mb            = 2048
  worker_timeout_seconds      = 150
  worker_ephemeral_storage_mb = 512
  worker_batch_size           = 5
  worker_batch_window_seconds = 0
  worker_max_concurrency      = 5
}

run "worker_mapping_and_least_privilege_env" {
  command = plan

  assert {
    condition     = contains(aws_lambda_event_source_mapping.worker.function_response_types, "ReportBatchItemFailures")
    error_message = "Worker SQS mapping must report partial batch failures."
  }

  assert {
    condition     = !contains(keys(aws_lambda_function.worker.environment[0].variables), "KF_API_KEYS")
    error_message = "Worker Lambda must not receive KF_API_KEYS."
  }

  assert {
    condition     = !contains(keys(aws_lambda_function.api.environment[0].variables), "KF_S3_ENDPOINT_URL")
    error_message = "API Lambda must not define local endpoint overrides."
  }

  assert {
    condition     = aws_lambda_function.worker.logging_config[0].log_format == "Text"
    error_message = "Keep Text log format so raw CloudWatch EMF JSON lines are preserved."
  }
}

run "reject_low_visibility_timeout" {
  command = plan

  variables {
    worker_timeout_seconds     = 150
    visibility_timeout_seconds = 300
  }

  expect_failures = [
    aws_lambda_function.worker,
  ]
}
