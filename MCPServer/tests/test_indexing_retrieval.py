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
    assert result.top_k == 2
    assert len(result.hits) == 2
    assert [hit.rank for hit in result.hits] == [1, 2]
    assert result.hits[0].score >= result.hits[1].score
    assert result.hits[0].source == "router.md"
