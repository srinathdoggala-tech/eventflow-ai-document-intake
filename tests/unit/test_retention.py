"""Tests for DynamoDB TTL retention fields and safe, tenant-scoped object cleanup."""

from datetime import UTC, datetime, timedelta
from typing import Any
from uuid import uuid7

from boto3.dynamodb.types import TypeDeserializer
from botocore.exceptions import ClientError

from knowledgeflow.adapters.dynamodb import DynamoJobRepository, DynamoRateLimiter
from knowledgeflow.domain.keys import result_key, upload_key
from knowledgeflow.domain.models import ChunkingOptions, ContentType, Job, JobStatus
from tests.unit.conftest import ALPHA, BETA, System, make_settings

_deserialise = TypeDeserializer().deserialize


def _decode(item: dict[str, Any]) -> dict[str, Any]:
    return {k: _deserialise(v) for k, v in item.items()}


class _FakeExceptions:
    ConditionalCheckFailedException = ClientError
    TransactionCanceledException = ClientError


class _RecordingDynamo:
    def __init__(self) -> None:
        self.exceptions = _FakeExceptions()
        self.puts: list[dict[str, Any]] = []
        self.transactions: list[list[dict[str, Any]]] = []
        self.updates: list[dict[str, Any]] = []

    def put_item(self, **kwargs: Any) -> None:
        self.puts.append(kwargs)

    def transact_write_items(self, TransactItems: list[dict[str, Any]]) -> None:
        self.transactions.append(TransactItems)

    def update_item(self, **kwargs: Any) -> dict[str, Any]:
        self.updates.append(kwargs)
        now = datetime(2026, 12, 29, tzinfo=UTC)
        return {
            "Attributes": {
                "PK": {"S": f"CLIENT#{ALPHA}"},
                "SK": {"S": f"JOB#{uuid7()}"},
                "client_id": {"S": ALPHA},
                "job_id": {"S": str(uuid7())},
                "document_id": {"S": str(uuid7())},
                "status": {"S": JobStatus.DELETED},
                "content_type": {"S": ContentType.TEXT},
                "size_bytes": {"N": "10"},
                "chunking": {"M": {"max_chars": {"N": "1200"}, "overlap_chars": {"N": "150"}}},
                "correlation_id": {"S": "trace-1234"},
                "created_at": {"S": now.isoformat().replace("+00:00", "Z")},
                "updated_at": {"S": now.isoformat().replace("+00:00", "Z")},
                "attempt": {"N": "0"},
            }
        }


def _job(now: datetime) -> Job:
    return Job(
        client_id=ALPHA,
        job_id=uuid7(),
        document_id=uuid7(),
        status=JobStatus.PENDING_UPLOAD,
        filename="report.pdf",
        content_type=ContentType.TEXT,
        size_bytes=10,
        chunking=ChunkingOptions(),
        correlation_id="trace-1234",
        created_at=now,
        updated_at=now,
    )


def test_pending_upload_and_idempotency_set_expected_ttls() -> None:
    settings = make_settings(
        pending_upload_ttl_seconds=3600,
        idempotency_ttl_seconds=7200,
        tombstone_ttl_seconds=86400,
    )
    ddb = _RecordingDynamo()
    repo = DynamoJobRepository(ddb, settings)  # type: ignore[arg-type]
    now = datetime(2026, 12, 29, 12, 0, tzinfo=UTC)
    job = _job(now)

    repo.create(job, idempotency_key="idem-key-01", request_hash="abc")
    [tx] = ddb.transactions
    idem_item = _decode(tx[0]["Put"]["Item"])
    job_item = _decode(tx[1]["Put"]["Item"])

    assert int(idem_item["expires_at"]) == int((now + timedelta(seconds=7200)).timestamp())
    assert int(job_item["expires_at"]) == int((now + timedelta(seconds=3600)).timestamp())


def test_claim_removes_ttl_and_mark_deleted_sets_tombstone_ttl() -> None:
    settings = make_settings(tombstone_ttl_seconds=86400)
    ddb = _RecordingDynamo()
    repo = DynamoJobRepository(ddb, settings)  # type: ignore[arg-type]
    now = datetime(2026, 12, 29, 12, 0, tzinfo=UTC)
    job_id = uuid7()

    repo.claim(
        ALPHA,
        job_id,
        lease_token="tok",
        now=now,
        lease_expires_at=now + timedelta(minutes=3),
        source_version_id="v1",
    )
    assert "REMOVE expires_at" in ddb.updates[0]["UpdateExpression"]

    assert repo.mark_deleted(ALPHA, job_id, now=now)
    delete_update = ddb.updates[1]
    assert "expires_at = :ttl" in delete_update["UpdateExpression"]
    assert int(_deserialise(delete_update["ExpressionAttributeValues"][":ttl"])) == int(
        (now + timedelta(seconds=86400)).timestamp()
    )


def test_rate_counter_ttl_expires_one_hour_after_window() -> None:
    settings = make_settings()
    ddb = _RecordingDynamo()
    limiter = DynamoRateLimiter(ddb, settings)  # type: ignore[arg-type]
    now = datetime(2026, 12, 29, 12, 0, 30, tzinfo=UTC)
    assert limiter.hit(ALPHA, "requests", limit=10, window_seconds=60, now=now).allowed
    window_end = datetime(2026, 12, 29, 12, 1, 0, tzinfo=UTC)
    ttl = int(_deserialise(ddb.updates[0]["ExpressionAttributeValues"][":expires"]))
    assert ttl == int((window_end + timedelta(hours=1)).timestamp())


def test_delete_cleanup_is_strictly_scoped_to_one_job_and_client(system: System) -> None:
    alpha_target = system.submit(b"delete me")
    alpha_keep = system.submit(b"keep alpha")
    beta_keep = system.submit(b"keep beta", client=BETA)
    for job_id, client in ((alpha_target, ALPHA), (alpha_keep, ALPHA), (beta_keep, BETA)):
        system.process(job_id, client=client)

    assert (
        system.api.delete(f"/v1/jobs/{alpha_target}", headers=system.headers(ALPHA)).status_code
        == 204
    )
    assert upload_key(ALPHA, alpha_target) not in system.store.sources
    assert result_key(ALPHA, alpha_target, 1) not in system.store.results

    # Unrelated jobs and other tenants must remain completely untouched.
    assert upload_key(ALPHA, alpha_keep) in system.store.sources
    assert result_key(ALPHA, alpha_keep, 1) in system.store.results
    assert upload_key(BETA, beta_keep) in system.store.sources
    assert result_key(BETA, beta_keep, 1) in system.store.results
