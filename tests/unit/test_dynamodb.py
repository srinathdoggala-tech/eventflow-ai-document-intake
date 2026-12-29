"""Database answers that DynamoDB Local cannot produce."""

from datetime import timedelta
from typing import Any
from uuid import uuid7

import boto3
import pytest
from botocore.exceptions import ClientError
from botocore.stub import Stubber

from knowledgeflow.adapters.dynamodb import DynamoJobRepository
from knowledgeflow.domain.models import ChunkingOptions, ContentType, Job, JobStatus, utc_now
from knowledgeflow.ports import IdempotencyRecord
from tests.unit.conftest import make_settings

NOW = utc_now()
JOB = Job(
    client_id="client-alpha",
    job_id=uuid7(),
    document_id=uuid7(),
    status=JobStatus.PENDING_UPLOAD,
    filename="a.txt",
    content_type=ContentType.TEXT,
    size_bytes=4,
    chunking=ChunkingOptions(),
    correlation_id="correlation",
    created_at=NOW,
    updated_at=NOW,
)


def create_during_a_conflict(expires_in: timedelta) -> tuple[IdempotencyRecord | None, str]:
    """Another request is changing the idempotency record, and an older record is found."""
    client = boto3.client("dynamodb", region_name="ap-southeast-2")
    original = str(uuid7())
    record: dict[str, Any] = {
        "job_id": {"S": original},
        "request_hash": {"S": "hash"},
        "expires_at": {"N": str(int((NOW + expires_in).timestamp()))},
    }
    with Stubber(client) as stub:
        stub.add_client_error(
            "transact_write_items",
            "TransactionCanceledException",
            modeled_fields={"CancellationReasons": [{"Code": "TransactionConflict"}]},
        )
        stub.add_response("get_item", {"Item": record})
        repository = DynamoJobRepository(client, make_settings())
        return repository.create(JOB, idempotency_key="key-12345", request_hash="hash"), original


def test_a_conflict_returns_the_job_of_a_valid_record() -> None:
    found, original = create_during_a_conflict(timedelta(hours=1))
    assert found is not None
    assert str(found.job_id) == original


def test_a_conflict_never_returns_the_job_of_an_expired_record() -> None:
    with pytest.raises(ClientError):  # The API answers 503, and the client can repeat it.
        create_during_a_conflict(-timedelta(hours=1))
