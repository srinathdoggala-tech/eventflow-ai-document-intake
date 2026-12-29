variable "processing_queue_name" {
  description = "Main SQS processing queue name."
  type        = string
}

variable "dead_letter_queue_name" {
  description = "SQS dead-letter queue name."
  type        = string
}

variable "visibility_timeout_seconds" {
  description = "Visibility timeout for the processing queue (must exceed lease timeout and be >= 6x Lambda timeout)."
  type        = number
}

variable "max_receive_count" {
  description = "Maximum delivery attempts before SQS redrives to the DLQ."
  type        = number
}

variable "documents_bucket_arn" {
  description = "ARN of the S3 documents bucket permitted to send ObjectCreated notifications."
  type        = string
}

variable "account_id" {
  description = "AWS account ID used to condition S3 -> SQS delivery."
  type        = string
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN. When null, SQS-managed SSE is enabled."
  type        = string
  default     = null
}

resource "aws_sqs_queue" "dlq" {
  name                      = var.dead_letter_queue_name
  message_retention_seconds = 1209600 # 14 days
  sqs_managed_sse_enabled   = var.kms_key_arn == null ? true : null
  kms_master_key_id         = var.kms_key_arn
}

resource "aws_sqs_queue" "processing" {
  name                       = var.processing_queue_name
  visibility_timeout_seconds = var.visibility_timeout_seconds
  message_retention_seconds  = 345600 # 4 days
  receive_wait_time_seconds  = 20
  sqs_managed_sse_enabled    = var.kms_key_arn == null ? true : null
  kms_master_key_id          = var.kms_key_arn

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.processing.arn]
  })
}

data "aws_iam_policy_document" "processing_policy" {
  statement {
    sid     = "AllowS3ObjectCreatedNotifications"
    effect  = "Allow"
    actions = ["sqs:SendMessage"]

    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }

    resources = [aws_sqs_queue.processing.arn]

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [var.documents_bucket_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["sqs:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [aws_sqs_queue.processing.arn]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_sqs_queue_policy" "processing" {
  queue_url = aws_sqs_queue.processing.id
  policy    = data.aws_iam_policy_document.processing_policy.json
}

data "aws_iam_policy_document" "dlq_policy" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["sqs:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [aws_sqs_queue.dlq.arn]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_sqs_queue_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id
  policy    = data.aws_iam_policy_document.dlq_policy.json
}

output "processing_queue_url" {
  description = "Processing queue URL."
  value       = aws_sqs_queue.processing.url
}

output "processing_queue_arn" {
  description = "Processing queue ARN."
  value       = aws_sqs_queue.processing.arn
}

output "processing_queue_name" {
  description = "Processing queue name."
  value       = aws_sqs_queue.processing.name
}

output "processing_queue_policy_id" {
  description = "Queue policy ID used by S3 notification depends_on."
  value       = aws_sqs_queue_policy.processing.id
}

output "dead_letter_queue_url" {
  description = "Dead-letter queue URL."
  value       = aws_sqs_queue.dlq.url
}

output "dead_letter_queue_arn" {
  description = "Dead-letter queue ARN."
  value       = aws_sqs_queue.dlq.arn
}

output "dead_letter_queue_name" {
  description = "Dead-letter queue name."
  value       = aws_sqs_queue.dlq.name
}
