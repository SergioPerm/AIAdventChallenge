from __future__ import annotations

from pathlib import Path

import pytest

from indexing_mcp_server.embedders import DeterministicEmbeddingProvider
from indexing_mcp_server.models import BuildConfig
from indexing_mcp_server.pipeline import IndexingPipeline
from indexing_mcp_server.server import search_index


@pytest.mark.asyncio
async def test_search_index_embeds_query_with_index_model_and_returns_ranked_hits(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    corpus = tmp_path / "corpus"
    output = tmp_path / "output"
    corpus.mkdir()
    (corpus / "router.md").write_text(
        "# MCP routing\n\nServer endpoints and qualified tool routing are registered here.",
        encoding="utf-8",
    )
    (corpus / "memory.md").write_text(
        "# Memory\n\nShort term, working, and long term memory layers.",
        encoding="utf-8",
    )
    support = corpus / "support"
    support.mkdir()
    (support / "auth.md").write_text(
        "# Authorization\n\nHTTP 401 means the submitted credential was not accepted.",
        encoding="utf-8",
    )
    await IndexingPipeline(output_directory=output, evaluation_path=tmp_path / "none").build(
        config=BuildConfig(
            corpus_root=corpus,
            fixed_size_words=8,
            fixed_overlap_words=2,
            structural_max_words=10,
            structural_overlap_words=2,
        ),
        embedder=DeterministicEmbeddingProvider(dimension=32),
    )

    class FakeOllamaProvider(DeterministicEmbeddingProvider):
        def __init__(self, *, model: str, base_url: str) -> None:
            super().__init__(dimension=32)
            self.model_name = model

    monkeypatch.setenv("MCP_INDEX_OUTPUT_DIR", str(output))
    monkeypatch.setattr(
        "indexing_mcp_server.server.OllamaEmbeddingProvider",
        FakeOllamaProvider,
    )

    result = await search_index(
        "Where are server endpoints and routing configured?",
        strategy="fixed",
        top_k=2,
    )

    assert result.run_id
    assert result.embedding_model == "deterministic-test-32"
    assert result.embedding_dimension == 32
    assert result.strategy == "fixed"
    assert result.retrieval_mode == "basic"
    assert result.original_query == "Where are server endpoints and routing configured?"
    assert result.retrieval_query == result.original_query
    assert result.candidate_k == 4
    assert result.top_k == 2
    assert result.similarity_threshold is None
    assert result.candidate_count >= len(result.hits)
    assert len(result.hits) == 2
    assert [hit.rank for hit in result.hits] == [1, 2]
    assert result.hits[0].score >= result.hits[1].score
    assert result.hits[0].source == "router.md"

    enhanced = await search_index(
        "MCP routing endpoints",
        original_question="Where is MCP routing configured?",
        retrieval_mode="enhanced",
        strategy="fixed",
        candidate_k=4,
        top_k=1,
        similarity_threshold=-1.0,
    )

    assert enhanced.retrieval_mode == "enhanced"
    assert enhanced.original_query == "Where is MCP routing configured?"
    assert enhanced.retrieval_query == "MCP routing endpoints"
    assert enhanced.candidate_k == 4
    assert enhanced.top_k == 1
    assert enhanced.similarity_threshold == -1.0
    assert enhanced.post_threshold_count == enhanced.candidate_count
    assert len(enhanced.hits) == 1
    assert enhanced.hits[0].rank == 1
    assert enhanced.hits[0].candidate_rank >= 1
    assert enhanced.hits[0].passed_threshold is True
    assert enhanced.filtered_count == len(enhanced.filtered_out)

    filtered = await search_index(
        "MCP routing endpoints",
        retrieval_mode="enhanced",
        strategy="fixed",
        candidate_k=4,
        top_k=1,
        similarity_threshold=1.0,
    )
    assert filtered.hits == []
    assert filtered.post_threshold_count == 0
    assert filtered.filtered_count == filtered.candidate_count
    assert all(item.passed_threshold is False for item in filtered.filtered_out)

    support_only = await search_index(
        "HTTP 401 authorization credential",
        strategy="fixed",
        top_k=1,
        source_prefix="support/",
    )
    assert [hit.source for hit in support_only.hits] == ["support/auth.md"]

    with pytest.raises(ValueError, match="corpus-relative"):
        await search_index("MCP routing", source_prefix="../support")

    with pytest.raises(ValueError, match="candidate_k"):
        await search_index(
            "MCP routing endpoints",
            retrieval_mode="enhanced",
            strategy="fixed",
            candidate_k=2,
            top_k=4,
        )
