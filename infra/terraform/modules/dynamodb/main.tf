variable "table_name" {
  description = "DynamoDB table name."
  type        = string
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key ARN. When null, DynamoDB uses AWS-owned encryption."
  type        = string
  default     = null
}

variable "enable_pitr" {
  description = "Enable point-in-time recovery backups."
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Prevent accidental table deletion."
  type        = bool
  default     = true
}

# Single-table design:
#   PK = CLIENT#<client_id>
#   SK = JOB#<uuidv7> | IDEMPOTENCY#<sha256> | RATE#<name>#<window_start>
resource "aws_dynamodb_table" "jobs" {
  name                        = var.table_name
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "PK"
  range_key                   = "SK"
  deletion_protection_enabled = var.deletion_protection

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = var.kms_key_arn
  }

  point_in_time_recovery {
    enabled = var.enable_pitr
  }
}

output "table_name" {
  description = "DynamoDB table name."
  value       = aws_dynamodb_table.jobs.name
}

output "table_arn" {
  description = "DynamoDB table ARN."
  value       = aws_dynamodb_table.jobs.arn
}
