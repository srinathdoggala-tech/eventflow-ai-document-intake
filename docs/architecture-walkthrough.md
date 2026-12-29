# EventFlow AI — Architecture Walkthrough Script

> **Format:** ~3-minute spoken walkthrough for engineering reviews, design discussions, or interviews.  
> **Scope note:** Local Docker Compose flows are implemented and tested; Terraform definitions are authored in [`infra/terraform/`](../infra/terraform/) and have **not** been deployed to live AWS.

---

## 1. Client Need (30 seconds)

"Downstream AI applications—like RAG study assistants or document Q&A services—all hit the same unglamorous problem: accepting untrusted PDF and text uploads safely, extracting clean text, keeping exact page citations, and surviving corrupt files or crashed workers.

Building that inside the chat API slows requests down and couples every app to parsing bugs. **EventFlow AI** moves ingestion behind a small asynchronous microservice: clients create a job, upload directly to object storage, and later collect a versioned `result.v1.json` contract containing deterministic chunks, Unicode offsets, and page ranges. By design, EventFlow AI stops at provenance-tagged chunks—embeddings, vector search, and LLMs belong to the consumer."

## 2. System Design (45 seconds)

"I kept files completely out of the API path. The client calls `POST /v1/jobs` with the filename, content type, and exact byte size, and optionally an `Idempotency-Key` and `X-Correlation-ID`. FastAPI writes the job and idempotency record in one DynamoDB transaction and returns a 15-minute presigned POST policy.

The client uploads straight to S3. On AWS, a native `s3:ObjectCreated:*` notification scoped to `uploads/` pushes an event to SQS. Locally, Docker Compose substitutes DynamoDB Local, RustFS, ElasticMQ, and a thin event bridge—while `services/` and `processing/` never import `boto3`, so the exact same domain and handler code runs locally and in Lambda via `Mangum` and SQS `ReportBatchItemFailures`."

## 3. Security & Isolation (35 seconds)

"Every document is treated as hostile and every extracted sentence as confidential:

- **Uploads & storage:** Presigned POST enforces one key, one content type, and exact byte count; filenames never enter object keys. Both buckets block public access, enable versioning and encryption, and enforce TLS-only policies.
- **Parser isolation:** PDFs run in a separate child process with zero AWS credentials or app settings inherited, capped on wall time, CPU, output size, and—on Linux—address space (`RLIMIT_AS`).
- **Tenant & IAM boundaries:** DynamoDB keys prefix every record with `CLIENT#<id>`, so foreign jobs return `404`, never `403`. API keys are stored as SHA-256 hashes with scopes and expiry. In Terraform, API and Worker have separate least-privilege roles with no wildcard `*` resources; the Worker never receives `KF_API_KEYS`, and API Gateway omits unauthenticated `GET /health/ready`.
- **Logs:** Structured JSON logs carry CloudWatch EMF metrics and correlation IDs—never filenames, document text, presigned URLs, or exception messages."

## 4. Failure Handling & Observability (40 seconds)

"Because SQS delivers **at least once**, EventFlow AI is built around idempotency and fencing rather than claiming 'exactly once':

- Every job state transition is a conditional DynamoDB update. Workers claim a lease token under the strict invariant `parser_timeout (120s) < lease (180s) < visibility_timeout (900s on AWS, >= 6x worker timeout)`.
- If a worker stalls and another takes over, the stale worker's publish fails its lease check and deletes its unreferenced result object.
- Transient failures release the job back to `QUEUED` with exponential backoff and jitter (`5s–300s`). After `max_receive_count` deliveries, the job is marked retryable `FAILED` and the message moves to the DLQ. Replay goes through the normal retry path—capped at `max_attempts` (10)—so it cannot loop forever.
- Correlation IDs are stored on the job record in DynamoDB, emitted on API and worker CloudWatch EMF logs, preserved on retries, and embedded in `result.v1.json`. CloudWatch alarms watch DLQ depth, queue age, Lambda errors/throttles, API 5xx, and `JobsFailed`."

## 5. One Open Decision (20 seconds)

"The main open decision before connecting a live production consumer is **service-to-service authentication**: today clients use static, SHA-256-hashed API keys stored in the Lambda environment (capped at 4 KB and requiring a restart to revoke). Before real multi-tenant traffic, I need to decide between **AWS IAM SigV4 signing** for internal AWS consumers versus **short-lived JWTs / OAuth2** issued by an identity provider—and move credential lookups out of Lambda env vars."
