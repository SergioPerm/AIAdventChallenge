from __future__ import annotations

import json
import sqlite3
import struct
from pathlib import Path

import pytest

from indexing_mcp_server.embedders import DeterministicEmbeddingProvider
from indexing_mcp_server.models import BuildConfig
from indexing_mcp_server.pipeline import IndexingPipeline
from indexing_mcp_server.storage import SQLiteIndexStorage


@pytest.mark.asyncio
async def test_pipeline_builds_both_strategies_embeddings_and_artifacts(tmp_path: Path) -> None:
    corpus = tmp_path / "corpus"
    output = tmp_path / "output"
    corpus.mkdir()
    (corpus / "README.md").write_text(
        "# Architecture\n\nRouting documentation.\n\n## Storage\n" + "SQLite vector index. " * 30,
        encoding="utf-8",
    )
    (corpus / "Service.swift").write_text(
        "struct Router {\n func routeTool() { }\n}\n\nfinal class Store {\n func save() { }\n}",
        encoding="utf-8",
    )
    questions = tmp_path / "questions.json"
    questions.write_text(
        json.dumps([{"query": "Where is routing documented?", "expected_source": "README.md"}]),
        encoding="utf-8",
    )
    pipeline = IndexingPipeline(output_directory=output, evaluation_path=questions)

    response = await pipeline.build(
        config=BuildConfig(
            corpus_root=corpus,
            fixed_size_words=12,
            fixed_overlap_words=3,
            structural_max_words=15,
            structural_overlap_words=3,
            embedding_batch_size=4,
        ),
        embedder=DeterministicEmbeddingProvider(dimension=32),
    )

    assert response.status == "completed"
    assert response.document_count == 2
    assert response.fixed.chunk_count > 0
    assert response.structural.chunk_count > 0
    assert response.embedding_dimension == 32
    assert Path(response.report_path).exists()
    assert Path(response.manifest_path).exists()
    assert Path(response.preview_path).exists()
    assert pipeline.summary().latest == response

    with SQLiteIndexStorage(Path(response.database_path)) as storage:
        source_summaries = storage.source_summaries()
        fixed_previews = storage.previews("fixed", limit=100, source="README.md")
        structural_previews = storage.previews("structural", limit=100, source="README.md")
        query_vector = (await DeterministicEmbeddingProvider(dimension=32).embed_batch(
            ["SQLite vector index"]
        ))[0]
        retrieval_hits = storage.search(
            strategy="fixed",
            query_vector=query_vector,
            limit=4,
        )
    assert any(item.source == "README.md" for item in source_summaries)
    assert fixed_previews and structural_previews
    assert all(item.source == "README.md" for item in fixed_previews + structural_previews)
    assert all(item.end_offset > item.start_offset for item in fixed_previews + structural_previews)
    assert 1 <= len(retrieval_hits) <= 4
    assert [item.rank for item in retrieval_hits] == list(range(1, len(retrieval_hits) + 1))
    assert retrieval_hits == sorted(retrieval_hits, key=lambda item: item.score, reverse=True)
    assert retrieval_hits[0].source == "README.md"

    with SQLiteIndexStorage(Path(response.database_path)) as storage:
        with pytest.raises(ValueError, match="does not match index dimension"):
            storage.search(strategy="fixed", query_vector=[1.0, 0.0], limit=4)

    connection = sqlite3.connect(response.database_path)
    try:
        chunk_count = connection.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
        embedding_count = connection.execute("SELECT COUNT(*) FROM embeddings").fetchone()[0]
        strategies = {row[0] for row in connection.execute("SELECT DISTINCT strategy FROM chunks")}
        dimension, blob = connection.execute(
            "SELECT dimension, vector_blob FROM embeddings LIMIT 1"
        ).fetchone()
    finally:
        connection.close()
    assert chunk_count == embedding_count
    assert strategies == {"fixed", "structural"}
    assert len(struct.unpack(f"<{dimension}f", blob)) == 32
    report = Path(response.report_path).read_text(encoding="utf-8")
    assert "Recall@3" in report
    assert "Side-by-side" in report


@pytest.mark.asyncio
async def test_failed_build_does_not_replace_latest_completed_index(tmp_path: Path) -> None:
    corpus = tmp_path / "corpus"
    corpus.mkdir()
    (corpus / "note.md").write_text("# Note\n\nValid content.", encoding="utf-8")
    pipeline = IndexingPipeline(output_directory=tmp_path / "output", evaluation_path=tmp_path / "none")
    first = await pipeline.build(
        config=BuildConfig(
            corpus_root=corpus,
            fixed_size_words=5,
            fixed_overlap_words=1,
            structural_max_words=5,
            structural_overlap_words=1,
        ),
        embedder=DeterministicEmbeddingProvider(),
    )
    empty = tmp_path / "empty"
    empty.mkdir()

    with pytest.raises(ValueError, match="No supported"):
        await pipeline.build(
            config=BuildConfig(
                corpus_root=empty,
                fixed_size_words=5,
                fixed_overlap_words=1,
                structural_max_words=5,
                structural_overlap_words=1,
            ),
            embedder=DeterministicEmbeddingProvider(),
        )

    assert pipeline.summary().latest is not None
    assert pipeline.summary().latest.run_id == first.run_id
