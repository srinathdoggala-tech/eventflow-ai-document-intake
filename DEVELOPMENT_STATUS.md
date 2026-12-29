# Development status

Last updated: 29 December 2026. This repository extends the MIT-licensed **KnowledgeFlow** base (original author: **Leo Alavi**; baseline macOS/OrbStack results below retained with attribution). **Modular AWS Terraform, `Dockerfile.lambda`, CloudWatch monitoring definitions, correlation-ID and retention tests, parser isolation hardening, auth migration guide, deployment/teardown docs, and the walkthrough video are added by Srinath Doggala.** **Nothing has been applied or verified against live AWS.**

| Phase | State |
| --- | --- |
| 1. Local MVP | **Complete, tested locally** |
| 2. Reliability and security | **Complete, tested locally** |
| 3. AWS infrastructure (Terraform) | **Authored, not applied / not AWS-verified**. See [docs/operations/aws-deployment.md](docs/operations/aws-deployment.md) and [AWS_LEARNING_ROADMAP.md](AWS_LEARNING_ROADMAP.md). |
| 4. Sylla integration | Standalone example only. The real connection needs explicit approval. |
| 5. Extensions | Not planned |

Nothing has been deployed. No AWS account has been used and no costs have been incurred.

## Done

**Phase 1:** job API, PDF and TXT extraction, chunks with page provenance, versioned result contract, OrbStack environment, demo.

**Phase 2**

- PDF parsing in a separate process with limits on time, memory and output, and without credentials
- API keys with scopes, expiry and rotation. Request and document limits per client.
- Upload policies tested against a storage server that enforces them
- Leases with fencing, exponential backoff with jitter, a total attempt limit, recovery from killed workers
- Dead-letter queue with commands to list and replay
- Structured logs, correlation identifiers, metrics in CloudWatch format, local summary
- Local data that survives `make down`
- Load test and crash test in a separate, temporary stack

**Preparation for AWS (authored 29 December 2026, not yet deployed)**

- Lambda entry points for the API and the worker, with partial batch responses (`ReportBatchItemFailures`)
- Shared `Dockerfile.lambda` (`public.ecr.aws/lambda/python:3.14`) using locked `uv export --require-hashes`
- Modular Terraform under `infra/terraform/`: `ecr`, `dynamodb`, `storage`, `queues`, `iam`, `compute`, `api_gateway`, and `monitoring`
- Native S3 `s3:ObjectCreated:*` (`uploads/` prefix) → SQS notification with conditioned queue policy (`aws:SourceArn` + `aws:SourceAccount`)
- Separate least-privilege IAM roles for API and Worker (no wildcard `*` resource grants; Worker omits `KF_API_KEYS`, `dynamodb:PutItem/Query/Scan`, `s3:PutObject` on documents, and `s3:GetObject` on results)
- API Gateway HTTP API v2 with explicit route allowlist (intentionally excludes unauthenticated `GET /health/ready`), throttling, and JSON access logging
- Pre-created CloudWatch log groups (explicit retention, `log_format = "Text"` to preserve EMF), SNS topic, 7 actionable metric alarms, and dashboard
- Native Terraform mock-provider tests (`infra/terraform/tests/stack.tftest.hcl` and module tests under `modules/*/tests/`)
- Deployment, post-deploy verification, and safe teardown guide in [docs/operations/aws-deployment.md](docs/operations/aws-deployment.md)
- Correlation ID propagation unit tests (`tests/unit/test_correlation.py`) and end-to-end integration test (`tests/integration/test_pipeline.py`)
- Local-only code in its own package, and settings that refuse to mix local and AWS values

## Verified results

Final audit on 28 December 2026: Apple M4, macOS 27.3.1, OrbStack.

| Command | Result |
| --- | --- |
| `make lint`, `make types` (strict) | passed |
| `make test` on macOS | 152 passed, 1 skipped (macOS does not enforce the memory limit) |
| Lint, types and unit tests in a clean Linux container | passed, 153 tests |
| `make test-integration` | 24 passed |
| `make audit` | runtime: no known vulnerabilities. Development tools: one accepted finding, see [SECURITY.md](SECURITY.md). |
| `make up demo` | both sample documents processed |
| `make crash-test` | 60 of 60 completed after 6 killed workers and a database restart, one result each |
| Outages of the event bridge, queue and storage, once by hand | no job lost, see [performance.md](docs/performance.md) |
| `make load-test` | no failed documents. 229 per minute with one worker, 671 with four. **Local figures that depend on how busy the laptop is**, see [performance.md](docs/performance.md). |
| `make down`, then `make up` | jobs, stored objects and queues identical before and after |
| TablePro 0.92.1 | connected, same 10 jobs as in the database ([guide](docs/operations/tablepro.md)) |
| Both Lambda handlers in the AWS Python 3.14 image, run locally | requests answered, a job without an upload failed as designed, only the malformed message returned to the queue |

Checked on 25 December 2026 and not repeated by hand: 200 uploads with one form left 1 version, and 0 after deleting the job (the integration tests cover a smaller case). Four hostile PDFs (compressed 1 GB stream, 3 million operators, deep nesting, page loop) each ended within 2 seconds.

GitHub Actions runs lint, strict types, the unit and integration tests, the dependency audit and the end-to-end demo on every push. The badge in the [README](README.md) shows the latest result.

## Corrected in the final audit

All five were found by reading the code and confirmed by a failing test before the fix. None of them lost a document.

| Defect | Effect before the fix |
| --- | --- |
| The key tool accepted `--days 0` | It printed a key that never expires. Now refused. |
| The answer to a successful "create" is lost and the SDK repeats the write | The API answered 500 although the job existed |
| A database conflict while an expired `Idempotency-Key` record still exists | The API could return an old job instead of 503 |
| Two temporary AWS error codes were missing from the list | 500 instead of 503 |
| A request body that is not valid text | Correct status 400, but the message spoke of routing |

## Investigated: Python crash reports on macOS

On 25 December 2026, macOS reported eight times that Python had quit unexpectedly. **The cause was a unit test, not the application.** `test_crash_or_exhaustion_is_a_permanent_failure` starts a child process that ends itself with a segmentation fault, to prove that a crashing parser does not harm the worker. In the first seven reports, the crashed thread was inside `os.kill`, called by the process itself. The eighth was produced on purpose by running only that test file.

The load and crash tests were not involved: they stop workers inside Linux containers, which macOS does not report. The test now ends its child with `SIGKILL`. The worker handles both signals in the same way, and macOS shows no window for this one.

### 29 December 2026 audit & verification (Windows 11 host)

| Check | Result |
| --- | --- |
| `uv run ruff check .` | passed (`All checks passed!`) |
| `uv run ruff format --check .` | passed (`92 files already formatted`) |
| `uv run mypy --platform linux` | passed (`Success: no issues found in 42 source files`) |
| `uv run mypy --platform win32` | passed (`Success: no issues found in 42 source files`) |
| `uv run pytest -m "not integration"` (Windows, Python 3.14.7) | **170 passed, 3 skipped** (POSIX-only `SIGKILL`, `RLIMIT_FSIZE`, `RLIMIT_AS` in `test_isolation.py`), 25 deselected |
| `terraform fmt -check -recursive` (`1.17.3`) | passed |
| `terraform init -backend=false` (`hashicorp/aws v5.100.0`) | passed |
| `terraform validate` (root + `storage`, `compute`, `api_gateway`) | passed (`Success! The configuration is valid.`) |
| `terraform test` (mock-provider) | **6 passed, 0 failed** (root: 1, `storage`: 2, `compute`: 2, `api_gateway`: 1) |
| `make test-integration` & Docker Compose startup | **passed in GitHub Actions Linux CI** (`f440341`, run #8 `52529332422`: `quality`, `terraform`, and `integration` all green); **blocked locally** on Windows (Docker Desktop stopped, WSL not installed) |
| Live AWS deployment / `terraform apply` | **not run** (explicit approval required; no cloud costs incurred) |

Fixes & improvements completed on 29 December 2026:

- Added `terraform` job to `.github/workflows/ci.yml` (`hashicorp/setup-terraform` pinned to `v4.0.1` SHA, running `fmt -check -recursive`, `init -backend=false`, `validate`, and all 6 mock-provider `.tftest.hcl` tests across root + modules).
- Bound `observability.correlation_id` in `DocumentProcessor._handle_unclaimed` when the job record exists so `message_ignored` and `extra_upload_removed` logs retain correlation IDs (`test_duplicate_ignored_delivery_retains_job_correlation_id`).
- Confirmed repository visibility is `public` on GitHub and commit `37ea4b3` passed Linux CI (`quality` + `integration` + `make up demo`).

- Guarded POSIX-only `resource` import and `setrlimit` calls in `src/knowledgeflow/processing/pdf.py` behind `sys.platform != "win32"` (Linux/macOS behavior unchanged), added `os.umask(0o077)` on POSIX, and skipped `SIGKILL` / `RLIMIT_FSIZE` / `RLIMIT_AS` tests on Windows in `tests/unit/test_isolation.py`.
- Strengthened PDF parser isolation in `src/knowledgeflow/processing/isolation.py`: empty temporary `cwd`, `close_fds=True`, and parent-side bounded stdout read (`max_chars * 4 + 2 MiB`) with unit tests (`test_child_runs_in_empty_isolated_working_directory`, `test_parent_bounds_oversized_parser_output`).
- Added `s3:ListBucket` on `documents_bucket_arn` to the Worker IAM role (`infra/terraform/modules/iam/main.tf`) so `head_object` returns `404 NoSuchKey`/`NoSuchVersion` instead of `403 AccessDenied` for missing uploads.
- Added optional prefix-scoped S3 retention rules (`documents_retention_days` for `uploads/`, `results_retention_days` for `results/`, default `null`) in Terraform + unit tests for DynamoDB TTLs and tenant-scoped cleanup in `tests/unit/test_retention.py`.
- Added scanned image-only PDF (no OCR), mixed blank/table-like multi-page PDF, realistic structured PDF, zero-page PDF, corrupt PDF, and multilingual/emoji/oversized TXT tests in `tests/documents.py` and `tests/unit/test_processing.py`.
- Fixed `tests/unit/test_correlation.py` and `tests/integration/test_pipeline.py` to format JSON logs synchronously on emit rather than after `correlation_id` contextvar reset.
- Added [docs/operations/auth-migration.md](docs/operations/auth-migration.md) (AWS IAM SigV4 & JWT migration path) and [docs/architecture-walkthrough.md](docs/architecture-walkthrough.md).
- Replaced leftover `KnowledgeFlow` display branding with `EventFlow AI` across docs, API title (`openapi.json` regenerated), sample PDF metadata (regenerated), and CloudWatch EMF namespace (`EventFlowAI` across Python, Terraform, tests, and deployment docs), keeping `src/knowledgeflow/`, `KF_*`, and local emulator names stable.

Nothing in `infra/terraform/` has been applied to AWS.

## Not verified

The adapters for S3, SQS and DynamoDB are validated against local emulators only. [What the emulators cannot show](ARCHITECTURE.md#what-the-emulators-cannot-show) lists the differences.

- **Anything on real AWS:** IAM, native S3 notifications, API Gateway, Lambda scaling and cold starts, whether CloudWatch accepts the metrics
- **Transaction conflicts in DynamoDB.** DynamoDB Local does not produce them. Unit tests simulate them.
- **Real-world PDFs.** Only synthetic documents were used, so extraction quality is unknown.
- **Cost per document.** This needs AWS measurements.

## Known limitations

- The parser process has limits but is not a full sandbox ([ADR 0007](docs/adr/0007-isolated-pdf-parsing.md)).
- API keys are static secrets ([ADR 0008](docs/adr/0008-client-access-control.md)).
- A job stays `PENDING_UPLOAD` until a worker picks it up ([ADR 0003](docs/adr/0003-job-state-and-leases.md)).
- An unused result object can remain if a worker is killed and no later attempt succeeds. Deleting the job removes it.
- Documents have no maximum age, and the daily quota does not cap total storage ([SECURITY.md](SECURITY.md)).
- No OCR. Tables and columns lose their structure.

## Starting point for Phase 3

1. Run `make setup`, `make up demo` and `make check`, to see that everything still works in 2027.
2. Check `make audit`. If Pillow has a fixed release, update it and remove the exception from the `Makefile`.
3. Read [What the emulators cannot show](ARCHITECTURE.md#what-the-emulators-cannot-show).
4. Start [milestone 0](AWS_LEARNING_ROADMAP.md#milestone-0-a-safe-account): a safe account with a budget alert, before any other resource.

Decide during Phase 3: how long documents are kept, how clients sign in, and the memory of the worker function. `terraform apply` needs explicit approval.
