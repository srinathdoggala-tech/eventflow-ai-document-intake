<div align="center">

<!-- Typing animation -->

[![Animated summary of KnowledgeFlow](https://readme-typing-svg.demolab.com?font=JetBrains+Mono&weight=700&size=20&duration=2800&pause=700&color=0EA5E9&center=true&vCenter=true&width=860&lines=Cloud-Native+Document+Processing+Platform;PDF+and+Text+%E2%86%92+Traceable+Chunks+for+AI;Python+%C2%B7+FastAPI+%C2%B7+S3+%C2%B7+SQS+%C2%B7+DynamoDB+APIs;Tested+Locally+%C2%B7+AWS+Deployment+Planned+for+2027)](https://readme-typing-svg.demolab.com)

<!-- Badges -->

[![CI](https://github.com/leoalavi/KnowledgeFlow/actions/workflows/ci.yml/badge.svg)](https://github.com/leoalavi/KnowledgeFlow/actions/workflows/ci.yml)

![License: MIT](https://img.shields.io/badge/License-MIT-f59e0b?style=for-the-badge)
![Python 3.14](https://img.shields.io/badge/Python_3.14-3776AB?style=for-the-badge&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=for-the-badge&logo=fastapi&logoColor=white)
![Pydantic](https://img.shields.io/badge/Pydantic-E92063?style=for-the-badge&logo=pydantic&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![177 Tests](https://img.shields.io/badge/177_Tests-6E9F18?style=for-the-badge&logo=pytest&logoColor=white)
![AWS Planned 2027](https://img.shields.io/badge/AWS_Planned_2027-0ea5e9?style=for-the-badge)

</div>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

# KnowledgeFlow – Cloud-Native Document Processing Platform

> **KnowledgeFlow turns uploaded documents into clean, traceable text chunks that AI applications can use.**

It is an asynchronous, event-driven service. Today it runs completely on a laptop, with local emulators of the AWS services it is designed for.

> **Status: Phases 1 and 2 are complete and tested locally. AWS deployment (Phase 3) is planned for 2027. It is not deployed to AWS and not connected to Sylla.**

| Part | State |
| --- | --- |
| API, worker, PDF and text processing, retries, access control | **Implemented**, tested locally and in CI |
| Database, storage and queue | **Implemented** against local emulators, never run against real AWS |
| Lambda entry points | **Implemented**, run only locally in the AWS Lambda Python image |
| Terraform, IAM, API Gateway, CloudWatch, deployment | **Planned**, see the [roadmap](AWS_LEARNING_ROADMAP.md) |
| Connection to Sylla | **Planned**. There is a standalone [example client](examples/sylla_ingestion.py) with synthetic documents. |

[DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) lists the test results and everything that is not verified.

**[Architecture](ARCHITECTURE.md)** · **[Development status](DEVELOPMENT_STATUS.md)** · **[AWS roadmap](AWS_LEARNING_ROADMAP.md)** · **[Security](SECURITY.md)** · **[Contributing](CONTRIBUTING.md)**

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## 🎯 The Problem

Every application that answers questions from documents needs the same unglamorous groundwork: accept files safely, extract text, split it sensibly, remember which page each piece came from, and cope with broken files and crashed workers. Built inside the application, that work slows down requests and is hard to reuse.

KnowledgeFlow does this work behind a small API. A client creates a job, uploads the file directly to object storage, and later collects a versioned JSON document.

### Relationship to Sylla and Syllabus Sync

[Syllabus Sync](https://github.com/leoalavi/syllabus-sync) is an educational platform, and Sylla is its AI study assistant. Sylla is the first intended consumer, but it is **not connected yet**.

| KnowledgeFlow | The consumer (for example Sylla) |
| --- | --- |
| Ingestion, validation, extraction, chunking | Embeddings, vector search, retrieval |
| Page numbers, offsets, checksums | Citations shown to users |
| Job status, retries, deletion | Conversations, agents, study workflows |

KnowledgeFlow has no chatbot, no embeddings and no vector database, by design.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## 🏗️ Architecture

```mermaid
flowchart LR
    C[Client] -->|1 create job| API[API<br/>FastAPI]
    API -->|conditional writes| DB[(DynamoDB<br/>jobs)]
    API -.->|2 presigned POST form| C
    C -->|3 upload file| S3D[(S3<br/>documents)]
    S3D -->|4 ObjectCreated event| Q[[SQS queue]]
    Q --> W[Worker<br/>PDF parser in a<br/>restricted process]
    W -->|lease and state| DB
    W -->|5 read one version| S3D
    W -->|6 result JSON| S3R[(S3<br/>results)]
    Q -.->|repeated failure| DLQ[[Dead-letter queue]]
    C -->|7 status, download link| API
```

The diagram uses the names of the AWS services. Locally, DynamoDB Local, RustFS and ElasticMQ take their place, and a small bridge forwards the storage events to the queue.

Files never pass through the API. [ARCHITECTURE.md](ARCHITECTURE.md) covers the state machine, failure handling and data model.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Technology Stack

| Choice | Reason |
| --- | --- |
| Python 3.14, FastAPI, Pydantic | Typed contracts, and OpenAPI generated from the code |
| S3, SQS and DynamoDB APIs | On AWS (planned): no servers to run, pay per use, and a natural fit for events |
| pypdf | Pure Python, so it is easy to package for Lambda |
| DynamoDB Local, RustFS, ElasticMQ | Free, persistent local emulation without an account ([ADR 0006](docs/adr/0006-persistent-local-emulators.md)) |
| uv, Ruff, mypy (strict), pytest | Locked dependencies and fast feedback |

Significant decisions are recorded in [docs/adr](docs/adr).

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## 🔒 Reliability and Security

- The queue delivers at least once, so processing is idempotent. KnowledgeFlow does not claim exactly-once execution.
- A worker holds a time-limited lease. Its token is checked when results are published, so a stalled worker cannot overwrite newer work.
- Each PDF is parsed in a separate process with limits on time, memory and output, and without credentials ([ADR 0007](docs/adr/0007-isolated-pdf-parsing.md)).
- Clients can only address their own jobs, because the client identifier is part of the database key.
- Upload forms are short-lived and signed for one key, one content type and one exact size.
- Logs contain identifiers, codes and timings, but no filenames or document text.

[SECURITY.md](SECURITY.md) contains the threat model and the known gaps.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## API

Authenticate with the `X-API-Key` header. A key belongs to one client and has scopes for reading, writing and deleting. Limits answer `429`, and temporary outages `503`, both with `Retry-After`.

| Request | Purpose |
| --- | --- |
| `POST /v1/jobs` | Create a job and get an upload form. Supports `Idempotency-Key`. |
| `POST /v1/jobs/{id}/upload-url` | Get a new upload form if the first one expired |
| `GET /v1/jobs/{id}` | Job status |
| `GET /v1/jobs?limit=&cursor=` | List jobs, newest first |
| `GET /v1/jobs/{id}/result` | Short-lived download link for the result |
| `POST /v1/jobs/{id}/retry` | Retry a failed or abandoned job |
| `DELETE /v1/jobs/{id}` | Permanently delete the document and its results |
| `GET /health/live`, `/health/ready` | Health checks |

The published contracts are [openapi.json](docs/contracts/openapi.json) and [result.v1.schema.json](docs/contracts/result.v1.schema.json). [Integrating a consumer](docs/integration.md) explains how to use them.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Quick Start

You need [OrbStack](docs/operations/orbstack.md) (or another Docker-compatible runtime), [uv](https://docs.astral.sh/uv/) and `make`. You do not need an AWS account.

```bash
make setup
make up
make demo
```

`make demo` submits two synthetic documents through the public API and prints the chunks:

```text
lecture-queues.pdf: 3 chunks
  lecture-queues.pdf, p. 1      425 chars  Queues and back pressure A queue separates the mom...
  lecture-queues.pdf, p. 1-2    469 chars  oldest message is therefore a better health signal...
  lecture-queues.pdf, p. 2-3    401 chars  message twice must leave the system in the same st...

study-notes.txt: 1 chunks
  study-notes.txt               476 chars  Study notes: reading a system diagram Start with t...
```

Interactive API documentation is at <http://localhost:8080/docs>. The local demo key is `local-dev-key-alpha`. `make metrics` summarises what happened. `make down` stops the containers and keeps the data. Only `make reset` deletes it.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Tests

```bash
make test               # unit tests, no containers
make test-integration   # against the local database, storage and queue
make check              # lint, types and all tests
make crash-test         # kill workers and restart the database during processing
make load-test          # measure throughput and latency
```

GitHub Actions runs the 153 unit tests and 24 integration tests on every push.

The integration tests create uniquely named resources and refuse any endpoint that is not on localhost. The last two commands use a separate, temporary stack. [Measured results](docs/performance.md) describe one laptop, not AWS.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Repository Layout

```text
src/knowledgeflow/  API, worker, document processing and storage adapters
tests/              Unit and integration tests
docs/               Contracts, decision records, operations and performance notes
examples/           Synthetic documents and the example Sylla client
local/              Local emulator configuration
scripts/            Load test, crash test, contract export and sample generation
```

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Known Limitations

- PDF and plain text only. Scanned PDFs are rejected with a clear error, because there is no OCR.
- Tables and multi-column layouts lose their structure during extraction.
- A job stays `PENDING_UPLOAD` after the upload until a worker picks it up ([ADR 0003](docs/adr/0003-job-state-and-leases.md)).
- API keys are static. Short-lived credentials are preferable before a production connection ([ADR 0008](docs/adr/0008-client-access-control.md)).
- IAM cannot be tested locally, and nothing has been verified on real AWS.
- There are no cost figures, because nothing has run on AWS.

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## Documentation Map

| Document | Path |
| --- | --- |
| Architecture | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Security | [SECURITY.md](SECURITY.md) |
| Development status | [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) |
| Learning guide | [LEARNING.md](LEARNING.md) |
| AWS roadmap | [AWS_LEARNING_ROADMAP.md](AWS_LEARNING_ROADMAP.md) |
| Performance | [docs/performance.md](docs/performance.md) |
| Decision records | [docs/adr](docs/adr) |
| Configuration | [docs/operations/configuration.md](docs/operations/configuration.md) |
| OrbStack | [docs/operations/orbstack.md](docs/operations/orbstack.md) |
| TablePro | [docs/operations/tablepro.md](docs/operations/tablepro.md) |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) |

<br/>

<img alt="" src="https://capsule-render.vercel.app/api?type=rect&color=0:0f172a,30:0ea5e9,60:22c55e,100:0f172a&height=2" width="100%"/>

<br/>

## 🎯 Project Governance

### License

Released under the **MIT License**; see [LICENSE](LICENSE).

### Maintainer

| Name | Role |
| --- | --- |
| Leo Alavi | Author |

<br/>

<div align="center">

[![LinkedIn](https://img.shields.io/badge/LinkedIn-Connect-0ea5e9?style=for-the-badge&logo=linkedin&logoColor=ffffff&labelColor=0f172a)](https://www.linkedin.com/in/leo-alavi/)
[![GitHub](https://img.shields.io/badge/GitHub-Follow-22c55e?style=for-the-badge&logo=github&logoColor=ffffff&labelColor=0f172a)](https://github.com/leoalavi)
[![Email](https://img.shields.io/badge/Email-Contact-f59e0b?style=for-the-badge&logo=gmail&logoColor=09090b&labelColor=0f172a)](mailto:leo@leoalavi.dev)

<br/>

_KnowledgeFlow is an independent, open-source project by Leo Alavi. It is not deployed to AWS._

</div>
