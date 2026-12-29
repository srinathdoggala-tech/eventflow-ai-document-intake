# AWS Deployment and Teardown Guide

> **Safety Notice:** This repository contains Terraform definitions under [`infra/terraform/`](../../infra/terraform/) and a Lambda image definition in [`Dockerfile.lambda`](../../Dockerfile.lambda). **Nothing has been deployed to AWS by automation, and no Terraform plan/apply has been executed against a live account.** Review costs, budgets, and IAM policies before running `terraform apply`.

## 1. Prerequisites

- AWS account with billing alarm / AWS Budgets alert configured
- Terraform `>= 1.9.0` (recommended `>= 1.10.0` for native S3 backend `use_lockfile = true`)
- AWS CLI v2 authenticated to the target account (prefer IAM Identity Center / temporary STS credentials, never long-lived keys in files)
- Docker with Buildx support (for building `arm64` or `x86_64` Lambda images)
- `uv` (to generate SHA-256 hashed API key entries locally)

## 2. Bootstrap Remote State (One-Time)

Create a private, versioned, encrypted S3 bucket outside this stack to store Terraform state, then copy and configure [`infra/terraform/backend.hcl.example`](../../infra/terraform/backend.hcl.example):

```bash
cp infra/terraform/backend.hcl.example infra/terraform/backend.hcl
# Edit backend.hcl with your state bucket name, region, and state key.
```

Uncomment `backend "s3" {}` in [`infra/terraform/versions.tf`](../../infra/terraform/versions.tf), then initialize:

```bash
cd infra/terraform
terraform init -backend-config=backend.hcl
```

To run static validation and mock-provider tests locally with **zero AWS access**:

```bash
cd infra/terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform test
```

## 3. Configure Environment Variables (No Plaintext Secrets)

```bash
cp infra/terraform/environments/prod.tfvars.example infra/terraform/environments/dev.tfvars
```

Generate API key hashes locally (the raw key is printed once and never stored in Terraform):

```bash
uv run python -m knowledgeflow.ops.api_keys client-alpha --days 90
```

Paste only the JSON array of `{ "client_id", "sha256", "scopes", "expires_at" }` objects into `api_keys_json` in your git-ignored `dev.tfvars`. Keep total Lambda environment variables under AWS's **4 KB** limit.

### Optional Customer-Managed KMS Key (`kms_key_arn`)

By default (`kms_key_arn = null`), encryption at rest is enabled everywhere using AWS-managed encryption (`AES256` on S3/ECR, SQS-managed SSE, DynamoDB AWS-owned encryption) with no extra KMS monthly key charge.

If you supply a customer-managed KMS key ARN (`kms_key_arn`), its **key policy** must also permit:
- `s3.amazonaws.com` to call `kms:GenerateDataKey*` and `kms:Decrypt` (required for S3 `ObjectCreated` → encrypted SQS)
- `logs.<region>.amazonaws.com` to call `kms:Encrypt*`, `kms:Decrypt*`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, and `kms:Describe*` (required for CloudWatch Logs encryption)

## 4. Deploy Sequence (Two-Phase for ECR Image Bootstrap)

Because Lambda functions require an existing image URI in ECR, bootstrap ECR first (or supply pre-existing `api_image_uri` / `worker_image_uri` digests):

### Step 4a — Create ECR Repository Only

```bash
cd infra/terraform
terraform plan -target=module.ecr -var-file=environments/dev.tfvars -out=ecr.tfplan
# Review ecr.tfplan carefully, then apply ONLY with explicit approval:
terraform apply ecr.tfplan
```

Capture the repository URL:

```bash
ECR_URL=$(terraform output -raw ecr_repository_url)
AWS_REGION="ap-southeast-2"
```

### Step 4b — Build, Tag, and Push `Dockerfile.lambda`

Both `api` and `worker` Lambdas share one container image; Terraform overrides `image_config.command` per function (`knowledgeflow.aws.api.handler` and `knowledgeflow.aws.worker.handler`).

```bash
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "${ECR_URL%/*}"

docker buildx build \
  --platform linux/arm64 \
  -f Dockerfile.lambda \
  -t "${ECR_URL}:v0.1.0" \
  --push \
  .
```

> Match `--platform` with `lambda_architecture` (`arm64` or `x86_64`). Prefer pinning `api_image_uri` and `worker_image_uri` to the pushed immutable `@sha256:...` digest in `dev.tfvars`.

### Step 4c — Review & Apply Full Stack

```bash
cd infra/terraform
terraform plan -var-file=environments/dev.tfvars -out=stack.tfplan
```

Verify in the plan output before applying:
- No plaintext API keys appear (only `api_keys_json` marked sensitive)
- Both S3 buckets have all 4 Public Access Block flags `true`, versioning `Enabled`, SSE enabled, and TLS-only bucket policy
- `aws_s3_bucket_notification.documents_to_sqs` listens for `s3:ObjectCreated:*` under `uploads/`
- `aws_lambda_event_source_mapping.worker` sets `function_response_types = ["ReportBatchItemFailures"]`
- `worker` Lambda has `KF_API_KEYS` omitted and `visibility_timeout_seconds >= 6 * worker_timeout_seconds`
- API Gateway routes exclude `GET /health/ready`

Apply only after explicit review and approval:

```bash
terraform apply stack.tfplan
```

If `alarm_email` was set, click the confirmation link sent by AWS SNS to activate alarm emails.

## 5. Post-Deployment Verification Checklist

Record results honestly in [`DEVELOPMENT_STATUS.md`](../../DEVELOPMENT_STATUS.md) once run against live AWS:

1. **Liveness check (public):** `curl -fsS "$(terraform output -raw api_endpoint)/health/live"` returns `200 {"status":"ok"}`.
2. **Readiness hidden (public):** `curl -i "$(terraform output -raw api_endpoint)/health/ready"` returns `404`.
3. **Auth enforced:** `curl -i "$(terraform output -raw api_endpoint)/v1/jobs"` returns `401`.
4. **End-to-end document intake:** Run `examples/sylla_ingestion.py` with `KNOWLEDGEFLOW_URL="$(terraform output -raw api_endpoint)"` and `KNOWLEDGEFLOW_API_KEY="<raw-key>"` using synthetic documents. Confirm `COMPLETED`, valid `result.v1.json`, and matching `processing.correlation_id`.
5. **CloudWatch EMF metrics:** Open the CloudWatch console → Metrics → `KnowledgeFlow` namespace (`Service=api`, `Service=worker`) and verify `Requests`, `JobsCompleted`, `ProcessingMs`, and `QueueWaitMs` appear (requires `log_format = "Text"`).
6. **Dashboard & alarms:** Confirm `terraform output -raw dashboard_name` displays API, Lambda, SQS, DLQ, DynamoDB, and EMF widgets.
7. **S3 private access check:** Verify direct unauthenticated `GET` to uploaded source and result URLs (without query string) returns `403`.
8. **IAM & conflict verification:** Trigger a duplicate/invalid upload, confirm `worker` emits `InvalidMessages` and the message lands in the DLQ after `max_receive_count` deliveries, and test `knowledgeflow.ops.dead_letters` replay.
9. **Cost review:** Check AWS Cost Explorer after 24–48 hours for Lambda duration, DynamoDB, S3, CloudWatch Logs, and SQS spend.

## 6. Key Invariants & Operational Notes

| Setting | Requirement | Why |
| --- | --- | --- |
| `parser_timeout < lease < visibility_timeout` | `120 < 180 < 900` (default) | Enforced by both `config.py` and Terraform preconditions |
| `visibility_timeout >= 6 * worker_timeout` | `900 >= 6 * 150` (default) | AWS recommendation for SQS → Lambda event source mappings |
| `worker_memory_mb >= parser_mib + 512` | `2048 >= 1024 + 512` (default) | Leaves headroom for Python runtime and `boto3` outside parser subprocess |
| `logging_config.log_format` | `"Text"` | Preserves raw JSON lines so CloudWatch parses `_aws` EMF envelopes |
| `KF_LOG_LEVEL` | `"INFO"` or `"DEBUG"` | Raising to `WARNING`/`ERROR` disables EMF metrics |

## 7. Teardown (Safe Destruction)

> **Warning:** Destruction permanently deletes uploaded documents, processed results, job history, queues, and logs. Confirm backups/exports before proceeding.

1. Set `deletion_protection = false` in `dev.tfvars` and apply if DynamoDB deletion protection is enabled.
2. Empty both **versioned** S3 buckets (all object versions **and** delete markers), or temporarily set `s3_force_destroy = true` on non-prod stacks only:
   ```bash
   DOCS_BUCKET=$(terraform output -raw documents_bucket_name)
   RESULTS_BUCKET=$(terraform output -raw results_bucket_name)
   # Inspect bucket contents before deleting anything.
   aws s3api list-object-versions --bucket "$DOCS_BUCKET"
   aws s3api list-object-versions --bucket "$RESULTS_BUCKET"
   ```
3. Delete remaining images inside ECR (since `force_delete = false` protects against accidental loss):
   ```bash
   aws ecr list-images --repository-name "$(terraform output -raw ecr_repository_url | cut -d/ -f2)"
   ```
4. Preview and run `terraform destroy`:
   ```bash
   cd infra/terraform
   terraform plan -destroy -var-file=environments/dev.tfvars -out=destroy.tfplan
   terraform apply destroy.tfplan
   ```
5. Verify in the AWS Console / Cost Explorer that no orphaned buckets, ECR images, log groups, KMS keys, or alarms remain.
6. Remove the remote state bucket manually only when you are sure no environment state is needed.
