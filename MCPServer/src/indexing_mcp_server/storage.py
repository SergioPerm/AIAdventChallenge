from __future__ import annotations

import json
import math
import sqlite3
import struct
from pathlib import Path
from typing import Any, Sequence

from .models import ChunkPreview, Document, EmbeddedChunk, IndexSourceSummary, RetrievalHit


SCHEMA = """
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS index_runs (
    run_id TEXT PRIMARY KEY,
    status TEXT NOT NULL,
    corpus_root TEXT NOT NULL,
    corpus_id TEXT NOT NULL,
    embedding_provider TEXT NOT NULL,
    embedding_model TEXT NOT NULL,
    embedding_dimension INTEGER,
    config_json TEXT NOT NULL,
    result_json TEXT,
    error_message TEXT,
    started_at TEXT NOT NULL,
    completed_at TEXT
);

CREATE TABLE IF NOT EXISTS documents (
    run_id TEXT NOT NULL,
    document_id TEXT NOT NULL,
    source TEXT NOT NULL,
    file_name TEXT NOT NULL,
    title TEXT NOT NULL,
    document_type TEXT NOT NULL,
    content_sha256 TEXT NOT NULL,
    size_bytes INTEGER NOT NULL,
    word_count INTEGER NOT NULL,
    char_count INTEGER NOT NULL,
    page_count INTEGER,
    load_status TEXT NOT NULL,
    error_message TEXT,
    PRIMARY KEY (run_id, document_id),
    FOREIGN KEY (run_id) REFERENCES index_runs(run_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS chunks (
    run_id TEXT NOT NULL,
    chunk_id TEXT NOT NULL,
    document_id TEXT NOT NULL,
    strategy TEXT NOT NULL,
    source TEXT NOT NULL,
    file_name TEXT NOT NULL,
    title TEXT NOT NULL,
    section TEXT NOT NULL,
    document_type TEXT NOT NULL,
    chunk_index INTEGER NOT NULL,
    start_offset INTEGER NOT NULL,
    end_offset INTEGER NOT NULL,
    page_number INTEGER,
    word_count INTEGER NOT NULL,
    char_count INTEGER NOT NULL,
    text TEXT NOT NULL,
    metadata_json TEXT NOT NULL,
    PRIMARY KEY (run_id, chunk_id),
    FOREIGN KEY (run_id, document_id) REFERENCES documents(run_id, document_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS embeddings (
    run_id TEXT NOT NULL,
    chunk_id TEXT NOT NULL,
    dimension INTEGER NOT NULL,
    vector_blob BLOB NOT NULL,
    vector_norm REAL NOT NULL,
    PRIMARY KEY (run_id, chunk_id),
    FOREIGN KEY (run_id, chunk_id) REFERENCES chunks(run_id, chunk_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS chunks_run_strategy ON chunks(run_id, strategy);
CREATE INDEX IF NOT EXISTS chunks_run_source ON chunks(run_id, source);
CREATE INDEX IF NOT EXISTS chunks_run_section ON chunks(run_id, section);
"""


class SQLiteIndexStorage:
    def __init__(self, database_path: Path) -> None:
        self.database_path = database_path
        database_path.parent.mkdir(parents=True, exist_ok=True)
        self.connection = sqlite3.connect(str(database_path))
        self.connection.row_factory = sqlite3.Row
        self.connection.executescript(SCHEMA)
        self.connection.commit()

    def close(self) -> None:
        self.connection.close()

    def __enter__(self) -> SQLiteIndexStorage:
        return self

    def __exit__(self, exc_type, exc, traceback) -> None:
        self.close()

    def begin_run(
        self,
        *,
        run_id: str,
        corpus_root: str,
        corpus_id: str,
        embedding_provider: str,
        embedding_model: str,
        config: dict[str, Any],
        started_at: str,
    ) -> None:
        self.connection.execute(
            """
            INSERT INTO index_runs (
                run_id, status, corpus_root, corpus_id, embedding_provider,
                embedding_model, config_json, started_at
            ) VALUES (?, 'building', ?, ?, ?, ?, ?, ?)
            """,
            (
                run_id,
                corpus_root,
                corpus_id,
                embedding_provider,
                embedding_model,
                json.dumps(config, ensure_ascii=False, sort_keys=True),
                started_at,
            ),
        )
        self.connection.commit()

    def save_index(
        self,
        *,
        run_id: str,
        documents: Sequence[Document],
        embedded_chunks: Sequence[EmbeddedChunk],
    ) -> None:
        document_rows = [
            (
                run_id,
                item.document_id,
                item.source,
                item.file_name,
                item.title,
                item.document_type,
                item.content_sha256,
                item.size_bytes,
                item.word_count,
                len(item.text),
                item.page_count,
                "loaded",
                None,
            )
            for item in documents
        ]
        chunk_rows = []
        embedding_rows = []
        for item in embedded_chunks:
            chunk = item.chunk
            chunk_rows.append(
                (
                    run_id,
                    chunk.chunk_id,
                    chunk.document_id,
                    chunk.strategy,
                    chunk.source,
                    chunk.file_name,
                    chunk.title,
                    chunk.section,
                    chunk.document_type,
                    chunk.chunk_index,
                    chunk.start_offset,
                    chunk.end_offset,
                    chunk.page_number,
                    chunk.word_count,
                    chunk.char_count,
                    chunk.text,
                    json.dumps(chunk.metadata, ensure_ascii=False, sort_keys=True),
                )
            )
            vector_blob = struct.pack(f"<{len(item.vector)}f", *item.vector)
            embedding_rows.append(
                (run_id, chunk.chunk_id, len(item.vector), vector_blob, item.vector_norm)
            )

        with self.connection:
            self.connection.executemany(
                """
                INSERT INTO documents (
                    run_id, document_id, source, file_name, title, document_type,
                    content_sha256, size_bytes, word_count, char_count, page_count,
                    load_status, error_message
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                document_rows,
            )
            self.connection.executemany(
                """
                INSERT INTO chunks (
                    run_id, chunk_id, document_id, strategy, source, file_name,
                    title, section, document_type, chunk_index, start_offset,
                    end_offset, page_number, word_count, char_count, text, metadata_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                chunk_rows,
            )
            self.connection.executemany(
                """
                INSERT INTO embeddings (
                    run_id, chunk_id, dimension, vector_blob, vector_norm
                ) VALUES (?, ?, ?, ?, ?)
                """,
                embedding_rows,
            )

    def complete_run(
        self,
        *,
        run_id: str,
        dimension: int,
        result: dict[str, Any],
        completed_at: str,
    ) -> None:
        self.connection.execute(
            """
            UPDATE index_runs
            SET status = 'completed', embedding_dimension = ?, result_json = ?, completed_at = ?
            WHERE run_id = ?
            """,
            (
                dimension,
                json.dumps(result, ensure_ascii=False, sort_keys=True),
                completed_at,
                run_id,
            ),
        )
        self.connection.commit()

    def fail_run(self, run_id: str, error_message: str, completed_at: str) -> None:
        self.connection.execute(
            """
            UPDATE index_runs
            SET status = 'failed', error_message = ?, completed_at = ?
            WHERE run_id = ?
            """,
            (error_message[:2_000], completed_at, run_id),
        )
        self.connection.commit()

    def cancel_run(self, run_id: str, completed_at: str) -> None:
        self.connection.execute(
            """
            UPDATE index_runs
            SET status = 'cancelled', error_message = 'Build cancelled', completed_at = ?
            WHERE run_id = ?
            """,
            (completed_at, run_id),
        )
        self.connection.commit()

    def latest_result(self) -> dict[str, Any] | None:
        row = self.connection.execute(
            """
            SELECT result_json FROM index_runs
            WHERE status = 'completed' AND result_json IS NOT NULL
            ORDER BY completed_at DESC LIMIT 1
            """
        ).fetchone()
        return json.loads(row["result_json"]) if row else None

    def latest_run_id(self) -> str | None:
        row = self.connection.execute(
            """
            SELECT run_id FROM index_runs
            WHERE status = 'completed'
            ORDER BY completed_at DESC LIMIT 1
            """
        ).fetchone()
        return str(row["run_id"]) if row else None

    def latest_embedding_config(self) -> tuple[str, str, int] | None:
        row = self.connection.execute(
            """
            SELECT run_id, embedding_model, embedding_dimension
            FROM index_runs
            WHERE status = 'completed' AND embedding_dimension IS NOT NULL
            ORDER BY completed_at DESC LIMIT 1
            """
        ).fetchone()
        if row is None:
            return None
        return str(row["run_id"]), str(row["embedding_model"]), int(row["embedding_dimension"])

    def search(
        self,
        *,
        strategy: str,
        query_vector: Sequence[float],
        limit: int,
    ) -> list[RetrievalHit]:
        config = self.latest_embedding_config()
        if config is None:
            return []
        run_id, _, dimension = config
        if len(query_vector) != dimension:
            raise ValueError(
                f"Query embedding dimension {len(query_vector)} does not match index dimension {dimension}"
            )

        rows = self.connection.execute(
            """
            SELECT c.chunk_id, c.strategy, c.source, c.file_name, c.title, c.section,
                   c.chunk_index, c.start_offset, c.end_offset, c.word_count, c.text,
                   e.dimension, e.vector_blob
            FROM chunks c
            JOIN embeddings e ON e.run_id = c.run_id AND e.chunk_id = c.chunk_id
            WHERE c.run_id = ? AND c.strategy = ?
            """,
            (run_id, strategy),
        ).fetchall()

        ranked: list[tuple[float, sqlite3.Row]] = []
        for row in rows:
            stored_dimension = int(row["dimension"])
            if stored_dimension != dimension:
                raise RuntimeError("Stored embeddings have inconsistent dimensions")
            vector = struct.unpack(f"<{stored_dimension}f", row["vector_blob"])
            score = sum(left * right for left, right in zip(query_vector, vector, strict=True))
            ranked.append((score, row))
        ranked.sort(key=lambda item: (-item[0], str(item[1]["chunk_id"])))

        selected: list[tuple[float, sqlite3.Row]] = []
        selected_chunk_ids: set[str] = set()
        selected_sources: set[str] = set()
        for item in ranked:
            source = str(item[1]["source"])
            if source in selected_sources:
                continue
            selected.append(item)
            selected_sources.add(source)
            selected_chunk_ids.add(str(item[1]["chunk_id"]))
            if len(selected) == limit:
                break
        if len(selected) < limit:
            for item in ranked:
                chunk_id = str(item[1]["chunk_id"])
                if chunk_id in selected_chunk_ids:
                    continue
                selected.append(item)
                selected_chunk_ids.add(chunk_id)
                if len(selected) == limit:
                    break
        selected.sort(key=lambda item: (-item[0], str(item[1]["chunk_id"])))

        return [
            RetrievalHit(
                rank=rank,
                score=round(score, 6),
                chunk_id=str(row["chunk_id"]),
                strategy=str(row["strategy"]),
                source=str(row["source"]),
                file_name=str(row["file_name"]),
                title=str(row["title"]),
                section=str(row["section"]),
                chunk_index=int(row["chunk_index"]),
                start_offset=int(row["start_offset"]),
                end_offset=int(row["end_offset"]),
                word_count=int(row["word_count"]),
                text=str(row["text"]),
            )
            for rank, (score, row) in enumerate(selected, start=1)
        ]

    def previews(
        self,
        strategy: str,
        limit: int = 6,
        source: str | None = None,
    ) -> list[ChunkPreview]:
        run_id = self.latest_run_id()
        if run_id is None:
            return []
        if source is None:
            rows = self.connection.execute(
                """
                SELECT chunk_id, strategy, source, file_name, title, section,
                       chunk_index, start_offset, end_offset, word_count, char_count, text
                FROM chunks WHERE run_id = ? AND strategy = ?
                ORDER BY source, chunk_index LIMIT ?
                """,
                (run_id, strategy, limit),
            ).fetchall()
        else:
            rows = self.connection.execute(
                """
                SELECT chunk_id, strategy, source, file_name, title, section,
                       chunk_index, start_offset, end_offset, word_count, char_count, text
                FROM chunks WHERE run_id = ? AND strategy = ? AND source = ?
                ORDER BY chunk_index LIMIT ?
                """,
                (run_id, strategy, source, limit),
            ).fetchall()
        return [ChunkPreview.model_validate(dict(row)) for row in rows]

    def source_summaries(self, limit: int = 500) -> list[IndexSourceSummary]:
        run_id = self.latest_run_id()
        if run_id is None:
            return []
        rows = self.connection.execute(
            """
            SELECT source,
                   MIN(title) AS title,
                   SUM(CASE WHEN strategy = 'fixed' THEN 1 ELSE 0 END) AS fixed_chunk_count,
                   SUM(CASE WHEN strategy = 'structural' THEN 1 ELSE 0 END) AS structural_chunk_count
            FROM chunks
            WHERE run_id = ?
            GROUP BY source
            HAVING fixed_chunk_count > 0 AND structural_chunk_count > 0
            ORDER BY source
            LIMIT ?
            """,
            (run_id, limit),
        ).fetchall()
        return [IndexSourceSummary.model_validate(dict(row)) for row in rows]

    def verify_round_trip(self, run_id: str, expected_count: int) -> None:
        row = self.connection.execute(
            """
            SELECT COUNT(*) AS chunk_count,
                   COUNT(e.chunk_id) AS embedding_count,
                   MIN(e.dimension) AS min_dimension,
                   MAX(e.dimension) AS max_dimension
            FROM chunks c
            LEFT JOIN embeddings e ON e.run_id = c.run_id AND e.chunk_id = c.chunk_id
            WHERE c.run_id = ?
            """,
            (run_id,),
        ).fetchone()
        if row is None or row["chunk_count"] != expected_count:
            raise RuntimeError("SQLite chunk count verification failed")
        if row["embedding_count"] != expected_count:
            raise RuntimeError("One or more chunks have no embedding")
        if row["min_dimension"] != row["max_dimension"]:
            raise RuntimeError("Stored embeddings have inconsistent dimensions")

        sample = self.connection.execute(
            "SELECT dimension, vector_blob FROM embeddings WHERE run_id = ? LIMIT 1",
            (run_id,),
        ).fetchone()
        if sample is None:
            raise RuntimeError("No stored embedding found for round-trip verification")
        vector = struct.unpack(f"<{sample['dimension']}f", sample["vector_blob"])
        if not vector or not math.isfinite(sum(value * value for value in vector)):
            raise RuntimeError("Stored embedding cannot be decoded")
