from __future__ import annotations

import asyncio
import hashlib
import math
import os
import time
import uuid
from datetime import UTC, datetime
from pathlib import Path

from .chunkers import FixedSizeChunker, StructuralChunker
from .embedders import EmbeddingProvider
from .evaluator import evaluate_strategy, load_questions
from .loaders import DocumentLoader
from .models import BuildConfig, BuildIndexResponse, EmbeddedChunk, IndexSummaryResponse
from .report import write_manifest, write_preview, write_report
from .storage import SQLiteIndexStorage


def default_output_directory() -> Path:
    configured = os.getenv("MCP_INDEX_OUTPUT_DIR")
    if configured:
        return Path(configured).expanduser().resolve()
    return Path(__file__).resolve().parents[2] / "output" / "document-index"


def default_evaluation_path() -> Path:
    return Path(__file__).resolve().parents[2] / "evaluation" / "aiadvent-questions.json"


class IndexingPipeline:
    def __init__(
        self,
        *,
        output_directory: Path | None = None,
        evaluation_path: Path | None = None,
    ) -> None:
        self.output_directory = (output_directory or default_output_directory()).resolve()
        self.evaluation_path = evaluation_path or default_evaluation_path()

    async def build(
        self,
        *,
        config: BuildConfig,
        embedder: EmbeddingProvider,
    ) -> BuildIndexResponse:
        config.validate()
        self.output_directory.mkdir(parents=True, exist_ok=True)
        database_path = self.output_directory / "aiadvent-index.sqlite3"
        report_path = self.output_directory / "chunking-comparison.md"
        manifest_path = self.output_directory / "index-manifest.json"
        preview_path = self.output_directory / "chunks-preview.jsonl"
        run_id = uuid.uuid4().hex
        started = time.perf_counter()
        started_at = datetime.now(UTC).isoformat()
        corpus_root = config.corpus_root.expanduser().resolve()
        corpus_id = hashlib.sha256(str(corpus_root).encode("utf-8")).hexdigest()[:20]
        config_payload = {
            "fixed_size_words": config.fixed_size_words,
            "fixed_overlap_words": config.fixed_overlap_words,
            "structural_max_words": config.structural_max_words,
            "structural_overlap_words": config.structural_overlap_words,
            "embedding_model": config.embedding_model,
            "embedding_batch_size": config.embedding_batch_size,
        }

        with SQLiteIndexStorage(database_path) as storage:
            storage.begin_run(
                run_id=run_id,
                corpus_root=str(corpus_root),
                corpus_id=corpus_id,
                embedding_provider=type(embedder).__name__,
                embedding_model=embedder.model_name,
                config=config_payload,
                started_at=started_at,
            )
            try:
                await embedder.health_check()
                corpus = DocumentLoader().load(corpus_root)
                fixed_chunker = FixedSizeChunker(
                    config.fixed_size_words, config.fixed_overlap_words
                )
                structural_chunker = StructuralChunker(
                    config.structural_max_words, config.structural_overlap_words
                )
                chunks = [
                    chunk
                    for document in corpus.documents
                    for chunk in fixed_chunker.chunk(document) + structural_chunker.chunk(document)
                ]
                if not chunks:
                    raise RuntimeError("Chunking produced no chunks")

                embedding_started = time.perf_counter()
                embedded_chunks: list[EmbeddedChunk] = []
                for batch_start in range(0, len(chunks), config.embedding_batch_size):
                    batch = chunks[batch_start : batch_start + config.embedding_batch_size]
                    vectors = await embedder.embed_batch([item.text for item in batch])
                    for chunk, vector in zip(batch, vectors, strict=True):
                        stored_norm = math.sqrt(sum(value * value for value in vector))
                        embedded_chunks.append(
                            EmbeddedChunk(
                                chunk=chunk,
                                vector=tuple(vector),
                                vector_norm=stored_norm,
                            )
                        )
                embedding_seconds = time.perf_counter() - embedding_started
                if embedder.dimension is None:
                    raise RuntimeError("Embedding provider did not report a dimension")

                storage.save_index(
                    run_id=run_id,
                    documents=corpus.documents,
                    embedded_chunks=embedded_chunks,
                )
                storage.verify_round_trip(run_id, len(chunks))

                questions = load_questions(self.evaluation_path)
                fixed_metrics, fixed_evaluation = await evaluate_strategy(
                    strategy="fixed",
                    embedded_chunks=embedded_chunks,
                    questions=questions,
                    embedder=embedder,
                    batch_size=config.embedding_batch_size,
                )
                structural_metrics, structural_evaluation = await evaluate_strategy(
                    strategy="structural",
                    embedded_chunks=embedded_chunks,
                    questions=questions,
                    embedder=embedder,
                    batch_size=config.embedding_batch_size,
                )
                duration = time.perf_counter() - started
                total_words = sum(item.word_count for item in corpus.documents)
                response = BuildIndexResponse(
                    run_id=run_id,
                    status="completed",
                    corpus_root=str(corpus.root),
                    document_count=len(corpus.documents),
                    skipped_count=len(corpus.skipped),
                    total_words=total_words,
                    estimated_pages=round(total_words / 250, 1),
                    embedding_model=embedder.model_name,
                    embedding_dimension=embedder.dimension,
                    fixed=fixed_metrics,
                    structural=structural_metrics,
                    duration_seconds=round(duration, 3),
                    embedding_seconds=round(embedding_seconds, 3),
                    database_path=str(database_path),
                    report_path=str(report_path),
                    manifest_path=str(manifest_path),
                    preview_path=str(preview_path),
                )
                write_report(
                    path=report_path,
                    corpus=corpus,
                    fixed=fixed_metrics,
                    structural=structural_metrics,
                    fixed_evaluation=fixed_evaluation,
                    structural_evaluation=structural_evaluation,
                    chunks=chunks,
                    embedding_model=embedder.model_name,
                    embedding_dimension=embedder.dimension,
                    duration_seconds=duration,
                    embedding_seconds=embedding_seconds,
                )
                write_manifest(
                    manifest_path,
                    {
                        **response.model_dump(),
                        "config": config_payload,
                        "supported_document_types": ["md", "txt", "swift", "py", "pdf", "toml"],
                        "skipped": [
                            {"source": item.source, "reason": item.reason} for item in corpus.skipped
                        ],
                    },
                )
                write_preview(preview_path, chunks)
                storage.complete_run(
                    run_id=run_id,
                    dimension=embedder.dimension,
                    result=response.model_dump(),
                    completed_at=datetime.now(UTC).isoformat(),
                )
                return response
            except asyncio.CancelledError:
                storage.cancel_run(run_id, datetime.now(UTC).isoformat())
                raise
            except Exception as error:
                storage.fail_run(run_id, str(error), datetime.now(UTC).isoformat())
                raise

    def summary(self) -> IndexSummaryResponse:
        database_path = self.output_directory / "aiadvent-index.sqlite3"
        if not database_path.exists():
            return IndexSummaryResponse(available=False, message="No completed document index yet")
        with SQLiteIndexStorage(database_path) as storage:
            result = storage.latest_result()
        if result is None:
            return IndexSummaryResponse(available=False, message="No completed document index yet")
        return IndexSummaryResponse(
            available=True,
            message="Latest completed document index",
            latest=BuildIndexResponse.model_validate(result),
        )
