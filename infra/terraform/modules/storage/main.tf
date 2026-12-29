variable "documents_bucket_name" {
  description = "Private S3 bucket name for uploaded source documents."
  type        = string
}

variable "results_bucket_name" {
  description = "Private S3 bucket name for processed JSON results."
  type        = string
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN. When null, SSE-S3 (AES256) is used."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow Terraform to delete non-empty buckets on destroy."
  type        = bool
  default     = false
}

variable "documents_noncurrent_expiration_days" {
  description = "Expire superseded source document versions after this many days."
  type        = number
  default     = 7
}

variable "results_noncurrent_expiration_days" {
  description = "Expire superseded result versions after this many days."
  type        = number
  default     = 30
}

variable "documents_retention_days" {
  description = "Optional current-object retention for uploads/ in days. Null disables expiration."
  type        = number
  default     = null
}

variable "results_retention_days" {
  description = "Optional current-object retention for results/ in days. Null disables expiration."
  type        = number
  default     = null
}

locals {
  buckets = {
    documents = {
      name                       = var.documents_bucket_name
      noncurrent_expiration_days = var.documents_noncurrent_expiration_days
      retention_days             = var.documents_retention_days
      retention_prefix           = "uploads/"
    }
    results = {
      name                       = var.results_bucket_name
      noncurrent_expiration_days = var.results_noncurrent_expiration_days
      retention_days             = var.results_retention_days
      retention_prefix           = "results/"
    }
  }
}

resource "aws_s3_bucket" "this" {
  for_each      = local.buckets
  bucket        = each.value.name
  force_destroy = var.force_destroy
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Versioning is mandatory on documents so workers pin reads to the first claimed VersionId,
# and enabled on results to match purge() deleting object versions on both buckets.
resource "aws_s3_bucket_versioning" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  rule {
    bucket_key_enabled = var.kms_key_arn != null

    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_arn != null ? "aws:kms" : "AES256"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  for_each = local.buckets
  bucket   = aws_s3_bucket.this[each.key].id

  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = each.value.noncurrent_expiration_days
    }
  }

  rule {
    id     = "remove-expired-delete-markers"
    status = "Enabled"

    filter {}

    expiration {
      expired_object_delete_marker = true
    }
  }

  dynamic "rule" {
    for_each = each.value.retention_days != null ? [each.value.retention_days] : []
    content {
      id     = "expire-current-objects"
      status = "Enabled"

      filter {
        prefix = each.value.retention_prefix
      }

      expiration {
        days = rule.value
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

data "aws_iam_policy_document" "tls_only" {
  for_each = aws_s3_bucket.this

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      each.value.arn,
      "${each.value.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "tls_only" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  policy   = data.aws_iam_policy_document.tls_only[each.key].json

  depends_on = [aws_s3_bucket_public_access_block.this]
}

output "documents_bucket_id" {
  description = "Documents bucket name/ID."
  value       = aws_s3_bucket.this["documents"].id
}

output "documents_bucket_arn" {
  description = "Documents bucket ARN."
  value       = aws_s3_bucket.this["documents"].arn
}

output "results_bucket_id" {
  description = "Results bucket name/ID."
  value       = aws_s3_bucket.this["results"].id
}

output "results_bucket_arn" {
  description = "Results bucket ARN."
  value       = aws_s3_bucket.this["results"].arn
}
