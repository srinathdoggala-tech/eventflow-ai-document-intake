# Root-level Terraform mock-provider tests (Terraform >= 1.9).
# Module-internal assertions live in modules/<name>/tests/*.tftest.hcl.
# Run all tests with:
#   cd infra/terraform
#   terraform init -backend=false
#   terraform test

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  project_name               = "eventflow-ai"
  environment                = "test"
  aws_region                 = "ap-southeast-2"
  create_ecr_repository      = false
  api_image_uri              = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/eventflow-ai:v0.1.0"
  worker_image_uri           = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/eventflow-ai:v0.1.0"
  worker_timeout_seconds     = 150
  visibility_timeout_seconds = 900
  worker_memory_mb           = 2048
}

run "root_stack_wiring" {
  command = plan

  assert {
    condition     = local.documents_bucket_name != local.results_bucket_name
    error_message = "Documents and results must use separate S3 buckets."
  }

  assert {
    condition     = contains(aws_s3_bucket_notification.documents_to_sqs.queue[0].events, "s3:ObjectCreated:*")
    error_message = "Documents bucket must trigger SQS on s3:ObjectCreated:* events."
  }

  assert {
    condition     = aws_s3_bucket_notification.documents_to_sqs.queue[0].filter_prefix == "uploads/"
    error_message = "S3 notification must be scoped to uploads/ prefix."
  }

  assert {
    condition     = module.dynamodb.table_name == "eventflow-ai-test-jobs"
    error_message = "Unexpected DynamoDB table name."
  }

  assert {
    condition     = aws_cloudwatch_log_group.api.retention_in_days == 30
    error_message = "API log group must configure explicit retention."
  }

  assert {
    condition     = aws_cloudwatch_log_group.worker.retention_in_days == 30
    error_message = "Worker log group must configure explicit retention."
  }

  assert {
    condition     = aws_cloudwatch_log_group.apigw.retention_in_days == 30
    error_message = "API Gateway access log group must configure explicit retention."
  }
}
