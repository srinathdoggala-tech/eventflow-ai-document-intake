variable "name_prefix" {
  description = "Prefix for IAM role and policy names."
  type        = string
}

variable "account_id" {
  description = "AWS account ID used to restrict AssumeRole."
  type        = string
}

variable "jobs_table_arn" {
  description = "DynamoDB jobs table ARN."
  type        = string
}

variable "documents_bucket_arn" {
  description = "S3 documents bucket ARN."
  type        = string
}

variable "results_bucket_arn" {
  description = "S3 results bucket ARN."
  type        = string
}

variable "processing_queue_arn" {
  description = "SQS processing queue ARN."
  type        = string
}

variable "api_log_group_arn" {
  description = "CloudWatch log group ARN for the API Lambda."
  type        = string
}

variable "worker_log_group_arn" {
  description = "CloudWatch log group ARN for the Worker Lambda."
  type        = string
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN."
  type        = string
  default     = null
}

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }
}

# --- API Lambda Role (never reads uploaded document contents, never consumes SQS) ---

resource "aws_iam_role" "api" {
  name               = "${var.name_prefix}-api-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "api" {
  statement {
    sid       = "WriteApiLogs"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${var.api_log_group_arn}:*"]
  }

  statement {
    sid    = "JobsTableApiAccess"
    effect = "Allow"
    actions = [
      "dynamodb:DescribeTable",
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:Query",
      "dynamodb:UpdateItem",
    ]
    resources = [var.jobs_table_arn]
  }

  # Presigned POST uploads execute under the API role; API never needs s3:GetObject on documents.
  statement {
    sid    = "DocumentsUploadAndPurge"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = ["${var.documents_bucket_arn}/uploads/*"]
  }

  statement {
    sid       = "DocumentsBucketMetadata"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:ListBucketVersions"]
    resources = [var.documents_bucket_arn]
  }

  # Presigned GET download URLs and purge on job deletion.
  statement {
    sid    = "ResultsReadAndPurge"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = ["${var.results_bucket_arn}/results/*"]
  }

  statement {
    sid       = "ResultsBucketMetadata"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:ListBucketVersions"]
    resources = [var.results_bucket_arn]
  }

  statement {
    sid    = "QueueRetryProducer"
    effect = "Allow"
    actions = [
      "sqs:GetQueueUrl",
      "sqs:GetQueueAttributes",
      "sqs:SendMessage",
    ]
    resources = [var.processing_queue_arn]
  }

  dynamic "statement" {
    for_each = var.kms_key_arn != null ? [var.kms_key_arn] : []
    content {
      sid    = "KmsAccess"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:GenerateDataKey",
      ]
      resources = [statement.value]
    }
  }
}

resource "aws_iam_role_policy" "api" {
  name   = "${var.name_prefix}-api-policy"
  role   = aws_iam_role.api.id
  policy = data.aws_iam_policy_document.api.json
}

# --- Worker Lambda Role (no PutItem/Query/Scan, no PutObject on documents, no GetObject on results) ---

resource "aws_iam_role" "worker" {
  name               = "${var.name_prefix}-worker-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "worker" {
  statement {
    sid       = "WriteWorkerLogs"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${var.worker_log_group_arn}:*"]
  }

  statement {
    sid       = "JobsTableWorkerAccess"
    effect    = "Allow"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [var.jobs_table_arn]
  }

  statement {
    sid    = "DocumentsReadAndCleanup"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = ["${var.documents_bucket_arn}/uploads/*"]
  }

  statement {
    sid       = "DocumentsListBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:ListBucketVersions"]
    resources = [var.documents_bucket_arn]
  }

  statement {
    sid    = "ResultsWriteAndCleanup"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = ["${var.results_bucket_arn}/results/*"]
  }

  statement {
    sid       = "ResultsListVersions"
    effect    = "Allow"
    actions   = ["s3:ListBucketVersions"]
    resources = [var.results_bucket_arn]
  }

  statement {
    sid    = "QueueConsumerAndDefer"
    effect = "Allow"
    actions = [
      "sqs:GetQueueUrl",
      "sqs:GetQueueAttributes",
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
    ]
    resources = [var.processing_queue_arn]
  }

  dynamic "statement" {
    for_each = var.kms_key_arn != null ? [var.kms_key_arn] : []
    content {
      sid    = "KmsAccess"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:GenerateDataKey",
      ]
      resources = [statement.value]
    }
  }
}

resource "aws_iam_role_policy" "worker" {
  name   = "${var.name_prefix}-worker-policy"
  role   = aws_iam_role.worker.id
  policy = data.aws_iam_policy_document.worker.json
}

output "api_role_arn" {
  description = "API Lambda execution role ARN."
  value       = aws_iam_role.api.arn
}

output "worker_role_arn" {
  description = "Worker Lambda execution role ARN."
  value       = aws_iam_role.worker.arn
}
