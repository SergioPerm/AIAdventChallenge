from __future__ import annotations

import json

from research_pipeline_mcp_server.summarizer import summarize_content


def test_summarize_search_json_preserves_query_points_and_sources() -> None:
    content = json.dumps(
        {
            "query": "Swift Concurrency",
            "results": [
                {
                    "title": "Swift",
                    "extract": (
                        "Swift concurrency uses async and await to express asynchronous work. "
                        "Structured concurrency keeps related child tasks in a clear hierarchy."
                    ),
                    "url": "https://example.com/swift",
                },
                {
                    "title": "Concurrency",
                    "extract": "Actors protect mutable state from concurrent access.",
                    "url": "https://example.com/concurrency",
                },
            ],
        }
    )

    summary = summarize_content(content, max_points=3)

    assert summary.title == "Swift Concurrency"
    assert len(summary.key_points) == 3
    assert "async and await" in summary.overview
    assert len(summary.sources) == 2
    assert "[Swift](https://example.com/swift)" in summary.markdown


def test_summarize_plain_text_uses_requested_title_and_limit() -> None:
    content = (
        "The first sufficiently long sentence explains the primary concept. "
        "The second sufficiently long sentence provides supporting context. "
        "The third sufficiently long sentence should not be selected."
    )

    summary = summarize_content(content, max_points=2, requested_title="Custom note")

    assert summary.title == "Custom note"
    assert len(summary.key_points) == 2
    assert summary.sources == []
    assert summary.markdown.startswith("# Custom note\n")


def test_summarize_deduplicates_sentences_and_sources() -> None:
    sentence = "This repeated sentence is long enough to become a summary point."
    content = json.dumps(
        {
            "query": "Duplicates",
            "results": [
                {"title": "One", "extract": sentence, "url": "https://example.com/one"},
                {"title": "One again", "extract": sentence, "url": "https://example.com/one"},
            ],
        }
    )

    summary = summarize_content(content, max_points=5)

    assert summary.key_points == [sentence]
    assert len(summary.sources) == 1
