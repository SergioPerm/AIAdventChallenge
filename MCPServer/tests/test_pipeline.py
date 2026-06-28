from __future__ import annotations

import hashlib

from documents_mcp_server.analyzer import compare_contents, render_report
from research_mcp_server.models import SearchResponse, SearchResult
from workspace_mcp_server.file_store import MarkdownFileStore


def test_cross_server_results_flow_through_comparison_report_save_and_verify(tmp_path) -> None:
    swift_result = SearchResponse(
        query="Swift Structured Concurrency",
        language="en",
        result_count=1,
        results=[
            SearchResult(
                title="Swift",
                extract=(
                    "Swift uses async and await for asynchronous operations. "
                    "Actors isolate mutable state and reduce data races."
                ),
                url="https://example.com/swift",
            )
        ],
    )
    kotlin_result = SearchResponse(
        query="Kotlin Structured Concurrency",
        language="en",
        result_count=1,
        results=[
            SearchResult(
                title="Kotlin",
                extract=(
                    "Kotlin coroutine scopes define a lifetime for asynchronous child jobs. "
                    "Cancellation propagates through the structured job hierarchy."
                ),
                url="https://example.com/kotlin",
            )
        ],
    )

    comparison = compare_contents(
        [swift_result.model_dump_json(), kotlin_result.model_dump_json()],
        max_points_per_item=4,
        requested_title="Structured Concurrency Comparison",
    )
    report = render_report(comparison.model_dump_json())
    store = MarkdownFileStore(tmp_path)
    saved = store.save(report.markdown, "structured-concurrency-comparison.md")
    verified = store.verify(saved.filename)
    written = (tmp_path / saved.filename).read_text()

    assert "async and await" in written
    assert "coroutine scopes" in written
    assert "https://example.com/swift" in written
    assert "https://example.com/kotlin" in written
    assert saved.bytes_written == len(report.markdown.encode())
    assert saved.sha256 == hashlib.sha256(report.markdown.encode()).hexdigest()
    assert verified.exists is True
    assert verified.sha256 == saved.sha256
