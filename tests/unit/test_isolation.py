"""The PDF parser runs in a child process that cannot hang, exhaust or spy on the worker."""

import sys
import time
from dataclasses import replace

import pytest

from knowledgeflow.domain.errors import DocumentError, FailureCode
from knowledgeflow.processing.isolation import (
    ExtractionLimits,
    ParserUnavailableError,
    parse_pdf_isolated,
)
from tests.documents import pdf

HOSTILE = "tests.unit.parsers.hostile"
LIMITS = ExtractionLimits(
    max_pages=10, max_chars=10_000, timeout_seconds=20, memory_bytes=512 * 1024**2
)


def run(behaviour: str, limits: ExtractionLimits = LIMITS) -> list[str]:
    return parse_pdf_isolated(behaviour.encode(), limits, module=HOSTILE)


def test_returns_the_pages() -> None:
    assert parse_pdf_isolated(pdf("One", "Two"), LIMITS) == ["One", "Two"]


def test_hanging_parser_is_killed_at_the_deadline() -> None:
    started = time.monotonic()
    with pytest.raises(DocumentError) as caught:
        run("hang", replace(LIMITS, timeout_seconds=1))
    assert time.monotonic() - started < 5
    assert (caught.value.code, caught.value.retryable) == (FailureCode.PROCESSING_TIMEOUT, True)


@pytest.mark.parametrize(
    "behaviour",
    [
        pytest.param(
            "crash",
            marks=pytest.mark.skipif(sys.platform == "win32", reason="Windows has no SIGKILL"),
        ),
        pytest.param(
            "output",
            marks=pytest.mark.skipif(
                sys.platform == "win32", reason="Windows does not enforce RLIMIT_FSIZE / SIGXFSZ"
            ),
        ),
        pytest.param(
            "memory",
            marks=pytest.mark.skipif(
                sys.platform in {"darwin", "win32"},
                reason="macOS and Windows do not enforce RLIMIT_AS",
            ),
        ),
    ],
)
def test_crash_or_exhaustion_is_a_permanent_failure(behaviour: str) -> None:
    with pytest.raises(DocumentError) as caught:
        run(behaviour)
    assert (caught.value.code, caught.value.retryable) == (FailureCode.LIMIT_EXCEEDED, False)


def test_a_broken_installation_is_not_blamed_on_the_document() -> None:
    with pytest.raises(ParserUnavailableError):
        run("fault")


def test_child_receives_no_credentials_or_settings(monkeypatch: pytest.MonkeyPatch) -> None:
    for name in ("AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "KF_API_KEYS"):
        monkeypatch.setenv(name, "secret")
    names = set(run("environment"))
    assert not {name for name in names if name.startswith(("AWS_", "KF_"))}


def test_parser_warnings_are_not_forwarded(capfd: pytest.CaptureFixture[str]) -> None:
    assert run("noise") == ["ok"]
    assert "quoted document text" not in "".join(capfd.readouterr())


def test_child_runs_in_empty_isolated_working_directory() -> None:
    import os  # noqa: PLC0415

    result = run("cwd")
    assert result[0] != os.getcwd()
    assert len(result) == 1, "isolated working directory must start empty"


def test_parent_bounds_oversized_parser_output() -> None:
    small_limits = replace(LIMITS, max_chars=1_000)
    with pytest.raises(DocumentError) as caught:
        run("big_json", small_limits)
    assert (caught.value.code, caught.value.retryable) == (FailureCode.LIMIT_EXCEEDED, False)
