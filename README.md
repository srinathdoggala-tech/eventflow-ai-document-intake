<div align="center">

<img src="docs/images/hero-banner.jpg" alt="EventFlow AI — Event-Driven AI Document Intake Microservice" width="100%" />

<br />

# EventFlow AI

**Event-driven AI document intake microservice with FastAPI, asynchronous processing, correlation-ID tracing, CloudWatch EMF telemetry, Docker Compose, modular AWS Terraform, and automated testing.**

<br />

[![CI](https://github.com/srinathdoggala-tech/eventflow-ai-document-intake/actions/workflows/ci.yml/badge.svg)](https://github.com/srinathdoggala-tech/eventflow-ai-document-intake/actions/workflows/ci.yml)
![Python 3.14](https://img.shields.io/badge/Python-3.14-3776AB?style=for-the-badge&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=for-the-badge&logo=fastapi&logoColor=white)
![Pydantic v2](https://img.shields.io/badge/Pydantic-v2-E92063?style=for-the-badge&logo=pydantic&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker_Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![AWS S3 · SQS · DynamoDB](https://img.shields.io/badge/AWS_APIs-S3_%C2%B7_SQS_%C2%B7_DynamoDB-FF9900?style=for-the-badge&logo=amazonaws&logoColor=white)
![pytest 173 unit · 25 integration](https://img.shields.io/badge/Tests-173_Unit_%C2%B7_25_Integration-6E9F18?style=for-the-badge&logo=pytest&logoColor=white)
![mypy strict](https://img.shields.io/badge/mypy-strict-2A6DB2?style=for-the-badge)
![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)

<br />

[Architecture](#-architecture) · [Demo Video](#-demo-walkthrough-video) · [Pipeline](#-document-to-chunk-pipeline) · [Quick Start](#-quick-start) · [API Reference](#-api-reference) · [Benchmarks](#-testing-verification--benchmarks) · [Security](#-security--reliability) · [Roadmap](#-roadmap)

<br />

<a href="docs/demo/eventflow-ai-demo.mp4">
  <img src="docs/demo/eventflow-ai-demo.gif" alt="EventFlow AI — Silent 1080p Architecture & Verification Walkthrough (click for full MP4)" width="100%" />
</a>

<sub><b>▶ <a href="docs/demo/eventflow-ai-demo.mp4">Watch full 1080p silent demo video (85 s, MP4, no audio)</a></b> · <a href="docs/architecture-walkthrough.md">Read the 3-minute walkthrough script</a> · Uses real repo diagrams, local test/Terraform outputs, and GitHub Actions CI run #8 (<code>f440341</code>).</sub>

</div>

---

## Evaluator TL;DR (15-Second Scan)

- **What it does:** Asynchronous event-driven microservice turning untrusted PDF/TXT uploads into deterministic, page-traceable JSON chunks (`result.v1.json`) via FastAPI, presigned S3 POST uploads, SQS/DLQ, DynamoDB conditional writes, and isolated PDF subprocess parsing.
- **Provenance:** Transparently extends Leo Alavi's MIT-licensed KnowledgeFlow base with modular AWS Terraform, IAM hardening, CloudWatch monitoring, CI checks, expanded tests, and docs — see [Provenance & Contributions](#provenance--contributions).
- **Verified in CI (`f440341`, run #8 — all 3 jobs green):** `quality` (`ruff`, `mypy --strict`, 173 unit tests, `pip-audit`), `integration` (Docker Compose emulators, 25 integration tests, `make up demo`), and `terraform` (`fmt`, `init -backend=false`, `validate`, 6/6 mock-provider tests).
- **Local run:** `make setup && make up && make demo` (or Docker Compose directly on Windows — see [Quick Start](#-quick-start)).
- **Deliberate omissions:** No chatbot, no embeddings, no vector DB, no OCR (`NO_EXTRACTABLE_TEXT`), no OpenTelemetry collector ([ADR 0009](docs/adr/0009-metrics-in-logs.md)), and **no live AWS `terraform apply`** (mock-tested only, zero cloud spend).
- **Key open decision:** Static SHA-256 API keys (4 KB Lambda env limit) → migrate to AWS IAM SigV4 or JWT/OAuth2 ([docs/operations/auth-migration.md](docs/operations/auth-migration.md)).

---

## Demo Walkthrough Video

Silent 1080p (`1920×1080`, H.264, no audio) step-by-step walkthrough covering problem scope, architecture, pipeline contract, state machine & retry invariants, least-privilege IAM, real `ruff`/`mypy`/`pytest` correlation-ID output, real Terraform validation/mock tests, live GitHub Actions CI run `#8` (`f440341`), and honest AWS verification status:

- **Full video:** [`docs/demo/eventflow-ai-demo.mp4`](docs/demo/eventflow-ai-demo.mp4) *(download or open directly in GitHub)*
- **Animated preview:** embedded above ([`docs/demo/eventflow-ai-demo.gif`](docs/demo/eventflow-ai-demo.gif))
- **Written script:** [`docs/architecture-walkthrough.md`](docs/architecture-walkthrough.md)

---

## Overview

Every RAG pipeline and AI document assistant needs the same hardened foundation before a single embedding is computed: accept untrusted uploads without choking the API server, verify file contents, isolate hostile PDF parsers, extract normalized text with page provenance, handle retries and crashed workers gracefully, and expose a versioned output contract.

**EventFlow AI** isolates all of that work behind a focused, asynchronous HTTP + queue microservice. Clients create a job, upload files **directly to object storage** via a constrained presigned POST policy, and retrieve clean, deterministic, page-traceable JSON chunks (`result.v1.json`) once processing completes.

> **No chatbot. No embeddings. No vector database.** By design, EventFlow AI owns ingestion and provenance so any downstream AI consumer can plug into a clean, versioned contract.

### Separation of Responsibilities

| EventFlow AI (This Service) | Downstream AI Consumer (e.g., RAG / Assistant) |
| --- | --- |
| Job intake, idempotency, rate limits & client isolation | Embeddings, vector storage & semantic retrieval |
| Direct presigned uploads & magic-byte validation | Prompt construction & untrusted-content framing |
| Isolated PDF/TXT extraction & Unicode normalization | Citations rendered in end-user conversations |
| Deterministic chunking with page offsets & SHA-256 IDs | Agent workflows, summarization & chat UX |
| Fencing leases, retries, dead-letter replay & deletion | Per-user authorization inside the consumer app |

### Implementation Status

Transparency matters more than buzzwords. Here is exactly what is built, tested locally, and planned:

| Component | Status | Notes |
| --- | --- | --- |
| FastAPI API, async worker, PDF/TXT parsing, chunking, retries, leases, RBAC scopes | **Implemented & Tested (CI + Local)** | Passing on Linux GitHub Actions CI (`f440341`, run #8) and on Windows (`170 passed, 3 POSIX-skipped`) |
| Storage, database & queue (`S3`, `DynamoDB`, `SQS` APIs) | **Implemented & Tested (Local Emulation / CI)** | Passing against Docker Compose emulators (`RustFS`, `DynamoDB Local`, `ElasticMQ`) in GitHub Actions Linux CI (`f440341`, run #8); **never** run on live AWS |
| Distributed correlation & observability | **Implemented & Locally Tested** | `X-Correlation-ID` propagated API → Job → Queue (`job.retry`) → Worker Logs → `result.v1.json` + CloudWatch EMF JSON logs; OpenTelemetry deferred ([ADR 0009](docs/adr/0009-metrics-in-logs.md)) |
| AWS Lambda handlers (`aws/api.py`, `aws/worker.py`) & `Dockerfile.lambda` | **Implemented (Not Yet Deployed)** | Handlers verified locally in the AWS Lambda Python 3.14 image with `Mangum` and `ReportBatchItemFailures`; `Dockerfile.lambda` authored, not yet built/pushed to ECR |
| AWS Terraform (`infra/terraform/`): S3, SQS+DLQ, DynamoDB, Lambda, API Gateway, IAM, CloudWatch, ECR | **Validated & Mock-Tested (Not Applied to AWS)** | `terraform fmt -check`, `init -backend=false`, `validate`, and **6/6** mock-provider `.tftest.hcl` tests pass on Terraform `1.17.3` (`aws v5.100.0`), including optional retention rules. **Not applied or verified on live AWS.** |
| Consumer integration | **Example Client** | Standalone runnable script in [examples/sylla_ingestion.py](examples/sylla_ingestion.py) using synthetic fixtures |

See [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) for the full audit trail and everything not yet verified against real AWS.

---

## Key Engineering Highlights

| Capability | How It Works |
| --- | --- |
| **Zero-Proxy Direct Uploads** | Files never flow through FastAPI (request bodies capped at 16 KiB). Clients receive a 15-minute presigned POST policy pinned to one object key, content type, and exact byte count. |
| **At-Least-Once Idempotency** | Duplicate SQS deliveries and retried client requests (`Idempotency-Key`) are safe via conditional DynamoDB writes and deterministic object keys. No false "exactly-once" claims. |
| **Fenced Worker Leases** | Workers acquire a time-limited lease token (`parser timeout 120s < lease 180s < visibility 240s`). Conditional publish checks prevent a stalled worker from overwriting newer attempts. |
| **Isolated PDF Parsing** | Every PDF is parsed in a child subprocess with hard limits on wall time, address space (Linux), and output size—and **zero** cloud credentials or app settings passed down ([ADR 0007](docs/adr/0007-isolated-pdf-parsing.md)). |
| **Single-Table Multi-Tenancy** | DynamoDB keys prefix every record with `CLIENT#<id>` (`JOB#<uuidv7>`, `IDEMPOTENCY#<sha256>`, `RATE#<name>#<window>`). Cross-tenant lookups return `404`, never `403`. |
| **Hardened API Contracts** | RFC 9457 `application/problem+json` errors, `Retry-After` on `429`/`503`, `Cache-Control: no-store`, `X-Content-Type-Options: nosniff`, and SHA-256 hashed API keys with scopes and expiry. |
| **Zero-PII Telemetry** | Structured JSON logs carry correlation IDs, codes, sizes, and timings using CloudWatch Embedded Metric Format (EMF, namespace `EventFlowAI`). Filenames, document text, presigned URLs, and exception messages are never logged. |
| **Clean Hexagonal Architecture** | `services/` and `processing/` never import `boto3`. Core failure semantics are tested deterministically with in-memory fakes and identically across local poller and Lambda handlers. |

---

## Architecture

<img src="docs/images/architecture-overview.jpg" alt="EventFlow AI Asynchronous Intake Architecture Diagram" width="100%" />

<br />

Files bypass the API completely. Locally, Docker Compose wires **DynamoDB Local**, **RustFS** (S3-compatible object storage), **ElasticMQ** (SQS-compatible queue), and a lightweight webhook-to-queue **event bridge** (`knowledgeflow.local.event_bridge`). On AWS, native S3 event notifications, Lambda, API Gateway, and Terraform replace only the outer infrastructure layer.

| Concern | Local (Docker Compose) | AWS Target (Phase 3 Planned) |
| --- | --- | --- |
| HTTP API | `uvicorn` | `aws/api.py` (`Mangum`) behind API Gateway |
| Async Worker | `local/poller.py` | `aws/worker.py` via SQS event source mapping |
| Storage → Queue | `local/event_bridge.py` | Native S3 `ObjectCreated` notification |
| Provisioning | `local/provision.py` | Terraform ([infra/terraform/](infra/terraform/)) — *validated & mock-tested, not applied* |
| Environment Guard | `KF_ENVIRONMENT=local` (emulator URLs required) | `KF_ENVIRONMENT=aws` (emulator URLs forbidden) |

<details>
<summary><strong>Deep Dive: Sequence Diagram &amp; Job State Machine (Mermaid)</strong></summary>

<br />

#### End-to-End Processing Flow

```mermaid
sequenceDiagram
    participant C as Client
    participant A as FastAPI API
    participant D as DynamoDB
    participant S as S3 (Documents / Results)
    participant Q as SQS Queue
    participant W as Worker (Subprocess)

    C->>A: POST /v1/jobs (filename, content_type, exact size)
    A->>D: TransactWrite: PENDING_UPLOAD (+ idempotency record)
    A-->>C: 201 job + presigned POST form
    C->>S: Multipart POST directly to documents bucket
    S->>Q: ObjectCreated (key, versionId)
    Q->>W: Deliver message
    W->>D: Conditional claim: PROCESSING + lease token + versionId
    W->>S: HEAD size check, GET exact object version
    W->>W: Parse in isolated child process, normalize & chunk
    W->>S: PUT results/{client}/{job}/{attempt}/result.json
    W->>D: Conditional COMPLETE (lease token must match)
    W->>Q: Delete message
    C->>A: GET /v1/jobs/{id}/result
    A-->>C: Short-lived presigned download URL
```

#### Conditional Job State Machine

```mermaid
stateDiagram-v2
    [*] --> PENDING_UPLOAD
    PENDING_UPLOAD --> PROCESSING: worker claims
    QUEUED --> PROCESSING: worker claims
    PROCESSING --> PROCESSING: lease expired, new worker
    PROCESSING --> COMPLETED
    PROCESSING --> QUEUED: temporary error (backoff + jitter)
    PROCESSING --> FAILED: permanent error or max deliveries
    FAILED --> QUEUED: client retry
    PROCESSING --> QUEUED: client retries expired lease
    QUEUED --> QUEUED: client retries lost message
    COMPLETED --> DELETED
    FAILED --> DELETED
    QUEUED --> DELETED
    PENDING_UPLOAD --> DELETED
    PROCESSING --> DELETED
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for the single-table schema, failure matrix, AWS limits, and emulator caveats.

</details>

---

## Document-to-Chunk Pipeline

<img src="docs/images/document-pipeline.jpg" alt="EventFlow AI Document-to-Chunk Pipeline" width="100%" />

<br />

1. **Upload** — Client uploads PDF or UTF-8 plain text directly to S3 using the size-locked presigned POST form. Subsequent uploads with the same form are pruned automatically; the first claimed version remains immutable.
2. **Isolate & Parse** — The worker validates content bytes (never trusting declared MIME headers) and parses PDFs inside an empty-`cwd`, resource-capped subprocess with bounded stdout reads using `pypdf`. **OCR is not supported** — scanned/image-only PDFs, encrypted PDFs, malformed files, and parser bombs fail fast with explicit error codes (`NO_EXTRACTABLE_TEXT`, `ENCRYPTED_DOCUMENT`, `MALFORMED_DOCUMENT`, `LIMIT_EXCEEDED`).
3. **Normalize** — Extracted text is normalized with Unicode code-point offsets and page-span mappings so every chunk retains exact source citations.
4. **Chunk & Deliver** — Character-based overlapping chunking (`max_chars`: 100–20,000, default `1200`; `overlap_chars`: default `150`, [ADR 0005](docs/adr/0005-character-based-chunking.md)) produces deterministic `chunk_id` and `sha256` digests written as `result.v1.json`.

<details>
<summary><strong>Example <code>result.v1.json</code> Output Structure</strong></summary>

```json
{
  "schema_version": "1.0",
  "document": {
    "document_id": "01950f4c-8d2e-7a10-b2a1-9c4f1d2e3a4b",
    "filename": "lecture-queues.pdf",
    "content_type": "application/pdf",
    "size_bytes": 4218,
    "sha256": "e3b0c44298fc1c149afbf4c8996fb924...",
    "page_count": 3
  },
  "text": "Queues and back pressure ...",
  "pages": [
    { "page_number": 1, "char_start": 0, "char_end": 480 }
  ],
  "chunks": [
    {
      "chunk_id": "01950f4c-8d2e-7a10-b2a1-9c4f1d2e3a4b-00000",
      "index": 0,
      "text": "Queues and back pressure A queue separates the moment...",
      "char_start": 0,
      "char_end": 425,
      "page_start": 1,
      "page_end": 1,
      "sha256": "9f86d081884c7d659a2feaa0c55ad015..."
    }
  ],
  "processing": {
    "job_id": "01950f4c-8d2e-7a10-b2a1-9c4f1d2e3a4b",
    "attempt": 1,
    "correlation_id": "req-7c2f1a8e-9b4d",
    "processed_at": "2026-12-28T12:00:00Z",
    "processor_version": "0.1.0",
    "extractor": "pypdf",
    "chunking": { "max_chars": 500, "overlap_chars": 80 }
  }
}
```

Full JSON Schema: [docs/contracts/result.v1.schema.json](docs/contracts/result.v1.schema.json). Integration guide: [docs/integration.md](docs/integration.md).

</details>

---

## Tech Stack

| Layer | Technology | Why |
| --- | --- | --- |
| **Runtime & API** | Python 3.14, FastAPI, Pydantic v2, Uvicorn | Strongly typed contracts with OpenAPI generated from source |
| **AWS Lambda Adapter** | Mangum *(optional `aws` extra)* | Reuses the exact FastAPI app behind API Gateway |
| **Cloud SDK & Parsing** | `boto3`, `pypdf` | Pure-Python PDF extraction keeps Lambda packaging simple |
| **Local Cloud Stack** | Docker Compose, `amazon/dynamodb-local:3.3.2`, `rustfs/rustfs:1.0.7`, `softwaremill/elasticmq:1.7.1` | Free, persistent local emulation with zero AWS account needed ([ADR 0006](docs/adr/0006-persistent-local-emulators.md)) |
| **Container Hardening** | Read-only root FS, `tmpfs /tmp`, `cap_drop: [ALL]`, `no-new-privileges`, `1536m` worker limit | Defense-in-depth defaults built into `compose.yaml` |
| **Quality & Security** | `uv`, `ruff`, `mypy` (strict), `pytest`, `pip-audit`, `pre-commit` | Locked builds, strict typing, vulnerability auditing, fast CI |
| **Infrastructure as Code** | Modular Terraform (`infra/terraform/`), ECR (`Dockerfile.lambda`) | S3, SQS+DLQ, DynamoDB, Lambda, API Gateway, least-privilege IAM, CloudWatch alarms/dashboard *(mock-tested, not applied)* |

---

## Quick Start

### Prerequisites

- **Docker** / **OrbStack** (see [docs/operations/orbstack.md](docs/operations/orbstack.md))
- **[uv](https://docs.astral.sh/uv/)** (manages Python 3.14 and locked dependencies)
- **`make`** (on Windows, use Git Bash, WSL, or run the underlying `uv` / `docker compose` commands from the [Makefile](Makefile))
- **No AWS account required.**

### Boot & Run the Demo

```bash
git clone https://github.com/srinathdoggala-tech/eventflow-ai-document-intake.git
cd eventflow-ai-document-intake

make setup   # Install locked deps, copy .env.example -> .env, install pre-commit hooks
make up      # Build & start DynamoDB Local, RustFS, ElasticMQ, Event Bridge, API & Worker
make demo    # Submit synthetic PDF + TXT through the public API and print extracted chunks
```

Without `make` (e.g., Windows PowerShell with Docker running):

```powershell
uv sync --locked
Copy-Item .env.example .env
docker compose up --build --detach --wait api worker
uv run python examples/sylla_ingestion.py
```

Expected demo output:

```text
lecture-queues.pdf: 3 chunks
  lecture-queues.pdf, p. 1      425 chars  Queues and back pressure A queue separates the mom...
  lecture-queues.pdf, p. 1-2    469 chars  oldest message is therefore a better health signal...
  lecture-queues.pdf, p. 2-3    401 chars  message twice must leave the system in the same st...

study-notes.txt: 1 chunks
  study-notes.txt               476 chars  Study notes: reading a system diagram Start with t...
```

### Helpful Local Endpoints & Commands

| Resource / Command | Purpose |
| --- | --- |
| `http://localhost:8080/docs` | Interactive Swagger UI *(enabled in `local` mode only)* |
| `local-dev-key-alpha` | Demo API key for `client-alpha` (`client-beta` key hash also in `.env.example`) |
| `make metrics` | Summarize structured EMF metrics and queue depths from container logs |
| `make dead-letters` / `make replay` | Inspect and safely replay jobs from the dead-letter queue |
| `make api-key CLIENT=my-app` | Generate a new random API key and its SHA-256 config entry |
| `make logs` | Tail structured JSON logs from `api` and `worker` |
| `make down` | Stop containers while **preserving** local volumes & data |
| `make reset` | Stop containers and **delete** all local volumes & data |

---

## API Reference

Authenticate protected routes with the `X-API-Key` header. Optionally pass `X-Correlation-ID` (`[A-Za-z0-9._-]{8,64}`) to trace requests end to end; invalid or missing values are replaced with a UUID.

| Method & Path | Scope | Status | Purpose |
| --- | --- | --- | --- |
| `POST /v1/jobs` | `jobs:write` | `201` / `200` | Create a job & receive a presigned POST upload form. Supports `Idempotency-Key` (`200` on replay). |
| `POST /v1/jobs/{job_id}/upload-url` | `jobs:write` | `200` | Issue a fresh presigned POST form if the first expired before upload |
| `GET /v1/jobs` | `jobs:read` | `200` | Paginated job list (`limit` 1–100, `cursor`), newest first via UUIDv7 |
| `GET /v1/jobs/{job_id}` | `jobs:read` | `200` | Retrieve current job status, attempt count, and failure details |
| `GET /v1/jobs/{job_id}/result` | `jobs:read` | `200` | Retrieve a short-lived presigned download URL for `result.v1.json` |
| `POST /v1/jobs/{job_id}/retry` | `jobs:write` | `202` | Re-queue a failed job or an abandoned/stale job |
| `DELETE /v1/jobs/{job_id}` | `jobs:delete` | `204` | Permanently delete source object versions, results, and filename metadata (idempotent) |
| `GET /health/live` | *public* | `200` | Process liveness probe |
| `GET /health/ready` | *public* | `200` / `503` | Dependency readiness check across DynamoDB, S3, and SQS *(do not expose publicly on AWS)* |

Errors use `application/problem+json` with `title`, `status`, `detail`, `code`, and `correlation_id`. Rate limits return `429` and transient dependency outages return `503`, both with `Retry-After`. Request bodies without `Content-Length` return `411`; bodies above 16 KiB return `413`.

- OpenAPI specification: [docs/contracts/openapi.json](docs/contracts/openapi.json)
- Result schema: [docs/contracts/result.v1.schema.json](docs/contracts/result.v1.schema.json)
- Runnable RAG ingestion client: [examples/sylla_ingestion.py](examples/sylla_ingestion.py) (`--output chunks.jsonl`)

### Key Configuration (`KF_*`)

Settings are validated via `pydantic-settings` in [src/knowledgeflow/config.py](src/knowledgeflow/config.py) — startup fails fast if `KF_ENVIRONMENT` mixes local and AWS settings or violates `parser_timeout < lease < visibility_timeout`.

| Variable | Default | Purpose |
| --- | --- | --- |
| `KF_ENVIRONMENT` | `local` | `local` requires emulator endpoints; `aws` forbids them |
| `KF_REQUESTS_PER_MINUTE` / `KF_DOCUMENTS_PER_DAY` | `300` / `1000` | Per-client atomic rate and quota limits |
| `KF_MAX_DOCUMENT_BYTES` / `KF_MAX_PAGES` | `25 MiB` / `2000` | Hard intake bounds |
| `KF_PARSER_TIMEOUT_SECONDS` | `120` | Subprocess kill timeout (must be `< KF_LEASE_SECONDS`) |
| `KF_PARSER_MEMORY_BYTES` | `1 GiB` | Subprocess address-space limit (enforced on Linux) |
| `KF_LEASE_SECONDS` / `KF_VISIBILITY_TIMEOUT_SECONDS` | `180` / `240` | Fencing lease & SQS visibility timeout |
| `KF_MAX_RECEIVE_COUNT` / `KF_MAX_ATTEMPTS` | `4` / `10` | Deliveries before DLQ / total lifetime attempts incl. retries |

Full reference and API key rotation guide: [docs/operations/configuration.md](docs/operations/configuration.md).

---

## Testing, Verification & Benchmarks

```bash
make lint               # Ruff lint + format check
make types              # mypy --strict
make test               # 173 unit tests (170 pass + 3 POSIX-skipped on Windows; all 173 on Linux)
make test-integration   # 25 integration tests against Docker Compose emulators
make check              # lint + types + unit + integration
make audit              # pip-audit dependency vulnerability scan (locked + hashed)
make crash-test         # Kill workers & restart DynamoDB mid-flight (temporary stack)
make load-test          # Throughput & latency benchmark (temporary stack)
# Terraform mock-provider tests (no AWS credentials required; requires Terraform >= 1.9):
cd infra/terraform && terraform init -backend=false && terraform validate && terraform test
```

Every push to `main` and every pull request runs **lint, strict types, unit tests, dependency audit, integration tests, the full containerized `make up demo` end-to-end check, and Terraform `fmt` / `validate` / mock-provider `test` (root + modules)** in [GitHub Actions](.github/workflows/ci.yml).

### Measured Local Results

> **Disclaimer:** These baseline figures in [docs/performance.md](docs/performance.md) are from the upstream audit on a single laptop (**Apple M4, 10 cores, 24 GB RAM, OrbStack, Python 3.14**) against local emulators—**not AWS**. Recent additions in this fork were verified on Windows 11 and GitHub Actions `ubuntu-latest` CI. Use these figures to understand system behavior and bottleneck shape, not cloud latency or cost.

| Check | Result |
| --- | --- |
| **Load test** (`90` docs, `8` parallel clients: TXT + 10p PDF + 60p PDF) | `0` failed · **229–273 docs/min** (1 worker) · **671–704 docs/min** (4 workers) on quiet host |
| **Latency (4 workers, Dec 25 run)** | Processing p50/p95: `277 / 404 ms` · Queue wait p50/p95: `1.8 / 3.3 s` · E2E p50/p95: `2.7 / 5.6 s` |
| **Crash recovery** (`60` × 150-page PDFs, `6` worker kills, DB restart) | **60 / 60 completed** · exactly `1` result object per job · `0` lost or duplicated |
| **Outage drills** (event bridge, SQS, S3 restarts; full container recreation) | **100% recovered**, zero lost jobs, `40` concurrent idempotent calls → `1` job |
| **Hostile PDFs** (1 GB bomb, 3M operators, deep nesting, page loop) | Each terminated cleanly within `2 s` without harming the worker |
| **Lambda images locally** (`aws/api.py`, `aws/worker.py` in Python 3.14 image) | Requests served, missing upload failed cleanly, partial batch returned only malformed message |

Full methodology and variance across busy vs. quiet host runs: [docs/performance.md](docs/performance.md).

---

## AWS Terraform Infrastructure

Modular Terraform definitions live in [`infra/terraform/`](infra/terraform/) alongside [`Dockerfile.lambda`](Dockerfile.lambda):

| Module | What It Provisions |
| --- | --- |
| `modules/ecr` | Optional private ECR repo, immutable tags, scan-on-push, lifecycle policy, AES256/KMS encryption |
| `modules/dynamodb` | Single-table `PK`/`SK`, `PAY_PER_REQUEST`, `expires_at` TTL, SSE, PITR, deletion protection |
| `modules/storage` | Private versioned `documents` & `results` S3 buckets, public access block, `BucketOwnerEnforced`, SSE, TLS-only policy, noncurrent & optional prefix-scoped retention lifecycle rules (`documents_retention_days`, `results_retention_days`) |
| `modules/queues` | SQS processing queue + 14-day DLQ, redrive & redrive-allow policies, SSE, TLS-only & conditioned `s3.amazonaws.com` send policy |
| `modules/iam` | Separate least-privilege API and Worker execution roles (zero wildcard `*` resource grants; Worker omits `KF_API_KEYS`, `PutItem`/`Query`/`Scan`, document `PutObject`, result `GetObject`) |
| `modules/compute` | Image-based API & Worker Lambdas (`log_format = "Text"` for raw EMF), SQS mapping with `ReportBatchItemFailures` & `maximum_concurrency`, invariant preconditions |
| `modules/api_gateway` | HTTP API v2 with explicit routes (**excludes** unauthenticated `GET /health/ready`), throttling, and JSON access logging |
| `modules/monitoring` | SNS topic (optional email), 7 actionable metric alarms (DLQ, queue age, Lambda errors/throttles, API 5xx, EMF `JobsFailed`), and CloudWatch overview dashboard |

Native S3 `s3:ObjectCreated:*` (`uploads/` prefix) → SQS notification is wired in [`infra/terraform/main.tf`](infra/terraform/main.tf). Follow **[docs/operations/aws-deployment.md](docs/operations/aws-deployment.md)** for remote state bootstrap, ECR image build/push, verification checklist, and safe teardown. **Never run `terraform apply` without reviewing costs and obtaining explicit approval.**

---

## Security & Reliability

- **Treat every document as hostile:** magic-byte inspection, PDF subprocess resource caps, no credentials passed to parser processes, filename stripping from object keys.
- **Strict tenant boundaries:** `CLIENT#<id>` in DynamoDB partition keys, hashed constant-time API key comparison, scoped & expiring credentials, `404` on foreign jobs.
- **Resilient retries:** exponential backoff with jitter (`5s` → `300s`), dead-letter queue inspection & safe replay (`make replay`), and TTL cleanup on idempotency records (24 h), counters (1 h post-window), abandoned uploads (7 d), and deleted jobs (30 d).

### Known Limitations

- Supports **PDF and UTF-8 plain text** only (no OCR; scanned PDFs fail with `NO_EXTRACTABLE_TEXT`).
- Tables and multi-column PDF layouts lose structural formatting during extraction.
- The parser subprocess enforces resource caps but is not a kernel sandbox ([ADR 0007](docs/adr/0007-isolated-pdf-parsing.md)).
- Windows unit-test compatibility: `src/knowledgeflow/processing/pdf.py` guards POSIX `resource` behind `sys.platform != "win32"` (preserving all Linux/macOS resource limits); `SIGKILL`, `RLIMIT_FSIZE`, and `RLIMIT_AS` tests skip automatically on Windows (`RLIMIT_AS` also skips on macOS). Production workers run in Linux containers only.
- Internal package naming kept stable: the Python package stays `src/knowledgeflow/`, env vars stay `KF_*`, and local Docker Compose defaults stay `knowledgeflow-local-*` to avoid breaking imports or existing local volumes. Display branding, OpenAPI title, and CloudWatch EMF namespace (`EventFlowAI`) use EventFlow AI.
- Static hashed API keys are loaded at startup; see [docs/operations/auth-migration.md](docs/operations/auth-migration.md) for the AWS IAM SigV4 / JWT migration path ([ADR 0008](docs/adr/0008-client-access-control.md)).
- IAM policies, DynamoDB transaction conflicts, native S3 notifications, CloudWatch EMF ingestion, cold starts, and per-document AWS cost are **not yet verified on live AWS**.

Full threat model and accepted dev-tool audit exception: [SECURITY.md](SECURITY.md).

---

## Repository Structure

```text
eventflow-ai-document-intake/
├── .github/workflows/ci.yml   # CI: lint, strict mypy, unit + integration tests, pip-audit, demo
├── compose.yaml               # Local hardened stack (DynamoDB Local, RustFS, ElasticMQ, API, Worker)
├── Dockerfile                 # Local FastAPI/worker container image
├── Dockerfile.lambda          # Shared AWS Lambda container image (API & Worker handler override)
├── Makefile                   # One-command developer, test, audit, DLQ, and benchmark workflows
├── infra/terraform/           # Modular AWS Terraform (ecr, dynamodb, storage, queues, iam, compute, api_gateway, monitoring)
│   ├── main.tf                # Root wiring + CloudWatch log groups + native S3 -> SQS notification
│   ├── environments/          # prod.tfvars.example (no secrets)
│   ├── tests/                 # Native Terraform mock-provider tests (.tftest.hcl)
│   └── modules/               # Scoped, reusable infrastructure modules
├── src/knowledgeflow/         # Core Python package (named knowledgeflow; env prefix KF_*)
│   ├── api/                   # FastAPI routes, Problem+JSON errors, auth, schemas
│   ├── worker/                # Transport-independent SQS message handler & validation
│   ├── services/              # Use cases (jobs.py, processor.py) — zero boto3 imports
│   ├── processing/            # Extraction, subprocess isolation, normalization, chunking
│   ├── domain/                # Job model, state machine, object keys, error codes
│   ├── adapters/              # DynamoDB, S3, and SQS port implementations
│   ├── aws/                   # Lambda entry points (Mangum API + partial-batch SQS worker)
│   ├── local/                 # Local-only poller, event bridge, provisioning, EMF log reporter
│   └── ops/                   # CLI tools for DLQ replay and API key generation
├── tests/                     # Unit (incl. correlation propagation) + integration tests + hostile fixtures
├── docs/
│   ├── demo/                  # Silent 1080p walkthrough MP4 + README preview GIF
│   ├── images/                # Visual assets used in this README
│   ├── adr/                   # 9 Architecture Decision Records
│   ├── contracts/             # Published openapi.json & result.v1.schema.json
│   └── operations/            # AWS deployment/teardown, configuration, OrbStack, and TablePro guides
├── examples/                  # Synthetic sample PDF/TXT & standalone ingestion client
└── scripts/                   # Load test, crash test, contract export & sample generators
```

---

## Roadmap

- [x] **Phase 1 — Local Core:** FastAPI job API, PDF/TXT extraction, deterministic chunking, `result.v1.json`, Docker Compose stack, end-to-end demo
- [x] **Phase 2 — Reliability & Security:** Subprocess PDF isolation, fencing leases, exponential backoff + jitter, DLQ replay, scoped/expiring API keys, rate limits, CloudWatch EMF structured logs, load & crash tests, Lambda handlers, correlation-ID propagation tests
- [ ] **Phase 3 — AWS Infrastructure & Terraform** *(in progress)*: Modular Terraform (`ecr`, `dynamodb`, `storage`, `queues`, `iam`, `compute`, `api_gateway`, `monitoring`), native S3 `ObjectCreated` → SQS trigger, least-privilege IAM, encryption, `ReportBatchItemFailures`, CloudWatch alarms/dashboard, `Dockerfile.lambda`, and deployment/teardown guide **authored, formatted, validated, and mock-tested (6/6)**. **Remaining:** approve & execute `terraform apply`, verify on live AWS, configure GitHub OIDC CI/CD, and measure real cost ([docs/operations/aws-deployment.md](docs/operations/aws-deployment.md))
- [ ] **Phase 4 — Consumer Integration:** Connect a live downstream RAG/AI consumer with short-lived service authentication and per-user ownership enforcement

---

## Documentation Map

| Guide | Path |
| --- | --- |
| Architecture Walkthrough Script | [docs/architecture-walkthrough.md](docs/architecture-walkthrough.md) |
| Architecture & Failure Matrix | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Development Status & Audit Log | [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) |
| Security & Threat Model | [SECURITY.md](SECURITY.md) |
| API Auth Migration Guide (IAM / JWT) | [docs/operations/auth-migration.md](docs/operations/auth-migration.md) |
| AWS Deployment & Teardown Guide | [docs/operations/aws-deployment.md](docs/operations/aws-deployment.md) |
| AWS & Terraform Learning Roadmap | [AWS_LEARNING_ROADMAP.md](AWS_LEARNING_ROADMAP.md) |
| Consumer Integration Guide | [docs/integration.md](docs/integration.md) |
| Local Performance & Crash Tests | [docs/performance.md](docs/performance.md) |
| Architecture Decision Records (9) | [docs/adr](docs/adr) |
| Configuration & Key Rotation | [docs/operations/configuration.md](docs/operations/configuration.md) |
| OrbStack Setup | [docs/operations/orbstack.md](docs/operations/orbstack.md) |
| TablePro Local DB Inspection | [docs/operations/tablepro.md](docs/operations/tablepro.md) |
| Learning Guide | [LEARNING.md](LEARNING.md) |
| Contributing Guide | [CONTRIBUTING.md](CONTRIBUTING.md) |

---

## Provenance & Contributions

This repository (**EventFlow AI**) is built upon the MIT-licensed **KnowledgeFlow** codebase by **Leo Alavi** ([MIT License](LICENSE)). Upstream attribution is intentionally preserved in [LICENSE](LICENSE) and [pyproject.toml](pyproject.toml).

| Origin | Scope |
| --- | --- |
| **Upstream base** *(Leo Alavi — KnowledgeFlow)* | Core FastAPI API, async worker, DynamoDB/S3/SQS adapters, local Docker Compose emulators (`DynamoDB Local`, `RustFS`, `ElasticMQ`), `pypdf` extraction & chunking, ADRs, baseline tests, example client (`examples/sylla_ingestion.py`), and the December 2026 macOS/OrbStack benchmark audit in [docs/performance.md](docs/performance.md). |
| **Additions & hardening in this repo** *(Srinath Doggala — EventFlow AI)* | Modular AWS Terraform (`infra/terraform/`: `ecr`, `dynamodb`, `storage`, `queues`, `iam`, `compute`, `api_gateway`, `monitoring`) + native S3 `ObjectCreated` → SQS trigger + `6/6` mock-provider `.tftest.hcl` suites; shared `Dockerfile.lambda`; least-privilege API/Worker IAM roles (incl. `s3:ListBucket` fix on Worker role for `404` vs `403` `head_object` handling); optional prefix-scoped S3 retention rules & TTL/cleanup tests (`tests/unit/test_retention.py`); parser isolation hardening (empty temp `cwd`, `close_fds=True`, bounded stdout read, POSIX `umask 0077`) & Windows test compatibility; correlation-ID propagation tests, synchronous JSON log capture fix, and `correlation_id` binding on ignored/duplicate messages; scanned image-only, mixed/table-like, zero-page, corrupt, and multilingual/oversized PDF/TXT tests; GitHub Actions `terraform` CI job; `EventFlowAI` CloudWatch EMF namespace & OpenAPI branding; deployment/teardown guide, IAM/JWT auth migration guide, walkthrough script, and silent 1080p walkthrough video/GIF. |

---

## Contributing & License

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for architecture rules, conditional-write test expectations, and contract versioning guidelines. Run `make check` and `make audit` before opening a pull request.

Released under the **MIT License** — see [LICENSE](LICENSE) for full terms and copyright notices (`Leo Alavi` for the upstream KnowledgeFlow base; `Srinath Doggala` for EventFlow AI additions and modifications).

<br />

<div align="center">

[![GitHub Repository](https://img.shields.io/badge/GitHub-eventflow--ai--document--intake-0EA5E9?style=for-the-badge&logo=github&logoColor=white&labelColor=0B1120)](https://github.com/srinathdoggala-tech/eventflow-ai-document-intake)
[![Profile](https://img.shields.io/badge/Maintainer-srinathdoggala--tech-22C55E?style=for-the-badge&logo=github&logoColor=white&labelColor=0B1120)](https://github.com/srinathdoggala-tech)

<sub><b>EventFlow AI</b> · Event-driven document intake built for reliability, provenance, and cloud portability.</sub>

</div>
