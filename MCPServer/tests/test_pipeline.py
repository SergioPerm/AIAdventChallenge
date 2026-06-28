from __future__ import annotations

import hashlib

from research_pipeline_mcp_server.file_store import MarkdownFileStore
from research_pipeline_mcp_server.models import SearchResponse, SearchResult
from research_pipeline_mcp_server.summarizer import summarize_content


def test_search_result_flows_through_summary_into_saved_file(tmp_path) -> None:
    search_result = SearchResponse(
        query="Swift Concurrency",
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

    summary = summarize_content(search_result.model_dump_json(), max_points=5)
    saved = MarkdownFileStore(tmp_path).save(summary.markdown, "swift-concurrency.md")
    written = (tmp_path / saved.filename).read_text()

    assert "async and await" in written
    assert "Actors isolate mutable state" in written
    assert "https://example.com/swift" in written
    assert saved.bytes_written == len(summary.markdown.encode())
    assert saved.sha256 == hashlib.sha256(summary.markdown.encode()).hexdigest()
