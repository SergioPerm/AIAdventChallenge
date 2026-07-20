from __future__ import annotations

from indexing_mcp_server.models import SimilarityHit
from indexing_mcp_server.retrieval import basic_retrieval, enhanced_retrieval, tokenize


def _candidate(
    rank: int,
    similarity: float,
    chunk_id: str,
    source: str,
    section: str,
    text: str,
) -> SimilarityHit:
    return SimilarityHit(
        candidate_rank=rank,
        similarity_score=similarity,
        chunk_id=chunk_id,
        strategy="fixed",
        source=source,
        file_name=source.rsplit("/", 1)[-1],
        title=source.rsplit("/", 1)[-1].split(".", 1)[0],
        section=section,
        chunk_index=0,
        start_offset=0,
        end_offset=len(text),
        word_count=len(text.split()),
        text=text,
    )


def test_enhanced_retrieval_filters_then_promotes_lexically_grounded_candidate() -> None:
    candidates = [
        _candidate(
            1,
            0.60,
            "generic",
            "notes.md",
            "Overview",
            "General architecture and unrelated documentation.",
        ),
        _candidate(
            2,
            0.55,
            "grounded",
            "AIAdvent/Mac/AIAdventMacApp.swift",
            "MCPServerConfiguration endpoints",
            "MCPServerConfiguration registers endpoint ports for local servers.",
        ),
        _candidate(
            3,
            0.35,
            "below-threshold",
            "legacy.md",
            "MCP endpoints",
            "MCP endpoint ports.",
        ),
    ]

    basic, _ = basic_retrieval(candidates, top_k=1)
    enhanced, filtered, post_threshold = enhanced_retrieval(
        candidates,
        retrieval_query="MCPServerConfiguration endpoint ports",
        similarity_threshold=0.40,
        top_k=1,
    )

    assert basic[0].chunk_id == "generic"
    assert enhanced[0].chunk_id == "grounded"
    assert enhanced[0].candidate_rank == 2
    assert enhanced[0].lexical_score > basic[0].lexical_score
    assert enhanced[0].score == round(
        0.85 * enhanced[0].similarity_score
        + 0.10 * enhanced[0].lexical_score
        + 0.05 * enhanced[0].metadata_score,
        6,
    )
    assert post_threshold == 2
    reasons = {item.chunk_id: item.filter_reason for item in filtered}
    assert reasons["generic"] == "passed threshold but ranked outside final top-k"
    assert "similarity 0.3500 < threshold 0.4000" == reasons["below-threshold"]


def test_tokenize_splits_identifiers_and_removes_stop_words() -> None:
    assert tokenize("How does MCPServerConfiguration_use-tools work?") == {
        "does",
        "mcpserver",
        "configuration",
        "use",
        "tools",
        "work",
    }
