"""Tests proving correlation ID propagation from API through queue, worker, logs, and result."""

import json
import logging
from collections.abc import Iterator
from typing import Any
from urllib.parse import quote
from uuid import UUID

import pytest

from knowledgeflow import observability
from knowledgeflow.aws import worker
from knowledgeflow.domain.keys import result_key, upload_key
from knowledgeflow.domain.models import JobStatus
from knowledgeflow.observability import JsonFormatter
from tests.unit.conftest import ALPHA, System


class _JsonLogCapture(logging.Handler):
    """Format records synchronously on emit, matching configure_logging in production."""

    def __init__(self) -> None:
        super().__init__(level=logging.INFO)
        self.setFormatter(JsonFormatter())
        self.entries: list[dict[str, Any]] = []

    def emit(self, record: logging.LogRecord) -> None:
        self.entries.append(json.loads(self.format(record)))


@pytest.fixture
def json_logs() -> Iterator[_JsonLogCapture]:
    handler = _JsonLogCapture()
    root = logging.getLogger("knowledgeflow")
    previous = root.level
    root.setLevel(logging.INFO)
    root.addHandler(handler)
    try:
        yield handler
    finally:
        root.removeHandler(handler)
        root.setLevel(previous)


def _s3_event_record(
    message_id: str, client_id: str, job_id: UUID, version_id: str
) -> dict[str, Any]:
    encoded_key = quote(upload_key(client_id, job_id), safe="")
    payload = {
        "Records": [
            {
                "eventName": "ObjectCreated:Post",
                "s3": {"object": {"key": encoded_key, "versionId": version_id}},
            }
        ]
    }
    return {
        "messageId": message_id,
        "receiptHandle": f"receipt-{message_id}",
        "body": json.dumps(payload),
        "attributes": {"ApproximateReceiveCount": "1", "SentTimestamp": "1798169606000"},
        "eventSource": "aws:sqs",
    }


def _retry_record(message_id: str, body: str) -> dict[str, Any]:
    return {
        "messageId": message_id,
        "receiptHandle": f"receipt-{message_id}",
        "body": body,
        "attributes": {"ApproximateReceiveCount": "1", "SentTimestamp": "1798169606000"},
        "eventSource": "aws:sqs",
    }


def _create_and_stage(
    system: System, data: bytes, correlation_id: str | None = None
) -> tuple[UUID, str]:
    extra = {"X-Correlation-ID": correlation_id} if correlation_id is not None else {}
    response = system.api.post(
        "/v1/jobs",
        headers=system.headers(ALPHA, **extra),
        json={"filename": "notes.txt", "content_type": "text/plain", "size_bytes": len(data)},
    )
    assert response.status_code == 201, response.text
    job_id = UUID(response.json()["job"]["job_id"])
    system.store.sources[upload_key(ALPHA, job_id)] = data
    return job_id, response.headers["X-Correlation-ID"]


def test_correlation_id_flows_api_to_s3_event_worker_logs_and_result(
    system: System, monkeypatch: pytest.MonkeyPatch, json_logs: _JsonLogCapture
) -> None:
    monkeypatch.setattr(worker, "_dependencies", lambda: (system.processor, system.queue))
    trace_id = "req-trace-0001"

    job_id, echoed = _create_and_stage(system, b"hello eventflow", correlation_id=trace_id)
    assert echoed == trace_id
    assert system.job(job_id).correlation_id == trace_id

    api_created = [e for e in json_logs.entries if e["message"] == "job_created"]
    assert len(api_created) == 1
    assert api_created[0]["correlation_id"] == trace_id

    event = {"Records": [_s3_event_record("msg-1", ALPHA, job_id, "v1")]}
    assert worker.handler(event, None) == {"batchItemFailures": []}

    completed_logs = [e for e in json_logs.entries if e["message"] == "job_completed"]
    assert len(completed_logs) == 1
    assert completed_logs[0]["correlation_id"] == trace_id

    stored = json.loads(system.store.results[result_key(ALPHA, job_id, attempt=1)])
    assert stored["processing"]["correlation_id"] == trace_id
    assert system.job(job_id).status is JobStatus.COMPLETED


def test_retry_preserves_original_correlation_id_through_queue_and_result(
    system: System, monkeypatch: pytest.MonkeyPatch, json_logs: _JsonLogCapture
) -> None:
    monkeypatch.setattr(worker, "_dependencies", lambda: (system.processor, system.queue))
    original_id = "orig-trace-1234"

    job_id, _ = _create_and_stage(system, b"retry me", correlation_id=original_id)
    write = system.store.write_result

    def fail_once(key: str, body: bytes) -> None:
        raise ConnectionError("transient storage outage")

    # Exhaust initial deliveries so the job becomes FAILED and retryable.
    monkeypatch.setattr(system.store, "write_result", fail_once)
    worker.handler(
        {"Records": [_s3_event_record("m-fail", ALPHA, job_id, "v1")]},
        None,
    )
    for attempt in range(2, system.settings.max_receive_count + 1):
        system.processor.process(ALPHA, job_id, version_id="v1", receive_count=attempt)
    assert system.job(job_id).status is JobStatus.FAILED

    # Trigger retry with a *different* HTTP X-Correlation-ID header.
    monkeypatch.setattr(system.store, "write_result", write)
    retry_response = system.api.post(
        f"/v1/jobs/{job_id}/retry",
        headers=system.headers(ALPHA, **{"X-Correlation-ID": "other-retry-9999"}),
    )
    assert retry_response.status_code == 202
    assert retry_response.headers["X-Correlation-ID"] == "other-retry-9999"

    # Verify the queued retry message carries the original job correlation_id.
    assert len(system.queue.sent) == 1
    sent_client, sent_job, sent_correlation = system.queue.sent[0]
    assert (sent_client, sent_job, sent_correlation) == (ALPHA, job_id, original_id)

    # Simulate SQS delivery of the retry message body produced by SqsProcessingQueue.send_retry.
    retry_body = json.dumps(
        {
            "type": "job.retry",
            "client_id": sent_client,
            "job_id": str(sent_job),
            "correlation_id": sent_correlation,
        }
    )
    assert worker.handler({"Records": [_retry_record("m-retry", retry_body)]}, None) == {
        "batchItemFailures": []
    }

    completed_logs = [e for e in json_logs.entries if e["message"] == "job_completed"]
    assert len(completed_logs) == 1
    assert completed_logs[0]["correlation_id"] == original_id

    finished = system.job(job_id)
    assert finished.status is JobStatus.COMPLETED
    assert finished.result_key is not None
    stored = json.loads(system.store.results[finished.result_key])
    assert stored["processing"]["correlation_id"] == original_id


def test_generated_correlation_id_propagates_when_header_missing_or_invalid(
    system: System, monkeypatch: pytest.MonkeyPatch, json_logs: _JsonLogCapture
) -> None:
    monkeypatch.setattr(worker, "_dependencies", lambda: (system.processor, system.queue))

    job_id, generated = _create_and_stage(system, b"auto id", correlation_id="bad header value!!")
    UUID(generated)  # Must be a valid replacement UUID.

    assert worker.handler(
        {"Records": [_s3_event_record("msg-auto", ALPHA, job_id, "v1")]},
        None,
    ) == {"batchItemFailures": []}

    completed_logs = [e for e in json_logs.entries if e["message"] == "job_completed"]
    assert completed_logs[-1]["correlation_id"] == generated
    stored = json.loads(system.store.results[result_key(ALPHA, job_id, attempt=1)])
    assert stored["processing"]["correlation_id"] == generated


def test_correlation_ids_do_not_leak_across_batch_records(
    system: System, monkeypatch: pytest.MonkeyPatch, json_logs: _JsonLogCapture
) -> None:
    monkeypatch.setattr(worker, "_dependencies", lambda: (system.processor, system.queue))

    first_id, _ = _create_and_stage(system, b"first document", correlation_id="batch-trace-aaa1")
    second_id, _ = _create_and_stage(system, b"second document", correlation_id="batch-trace-bbb2")

    observability.correlation_id.set("sentinel-before")
    try:
        event = {
            "Records": [
                _s3_event_record("msg-a", ALPHA, first_id, "v1"),
                _s3_event_record("msg-b", ALPHA, second_id, "v2"),
            ]
        }
        assert worker.handler(event, None) == {"batchItemFailures": []}
        assert observability.correlation_id.get() == "sentinel-before"
    finally:
        observability.correlation_id.set(None)

    completed_by_job = {
        entry["job_id"]: entry["correlation_id"]
        for entry in json_logs.entries
        if entry["message"] == "job_completed"
    }
    assert completed_by_job[str(first_id)] == "batch-trace-aaa1"
    assert completed_by_job[str(second_id)] == "batch-trace-bbb2"

    first_result = json.loads(system.store.results[result_key(ALPHA, first_id, attempt=1)])
    second_result = json.loads(system.store.results[result_key(ALPHA, second_id, attempt=1)])
    assert first_result["processing"]["correlation_id"] == "batch-trace-aaa1"
    assert second_result["processing"]["correlation_id"] == "batch-trace-bbb2"


def test_duplicate_ignored_delivery_retains_job_correlation_id(
    system: System, monkeypatch: pytest.MonkeyPatch, json_logs: _JsonLogCapture
) -> None:
    monkeypatch.setattr(worker, "_dependencies", lambda: (system.processor, system.queue))
    trace_id = "dup-trace-5678"
    job_id, _ = _create_and_stage(system, b"once only", correlation_id=trace_id)

    event = {"Records": [_s3_event_record("msg-first", ALPHA, job_id, "v1")]}
    assert worker.handler(event, None) == {"batchItemFailures": []}
    assert worker.handler(
        {"Records": [_s3_event_record("msg-dup", ALPHA, job_id, "v1")]}, None
    ) == {"batchItemFailures": []}

    ignored = [e for e in json_logs.entries if e["message"] == "message_ignored"]
    assert len(ignored) == 1
    assert ignored[0]["correlation_id"] == trace_id
