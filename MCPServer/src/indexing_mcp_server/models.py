from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, Field


StrategyName = Literal["fixed", "structural"]


@dataclass(slots=True, frozen=True)
class PageSpan:
    page_number: int
    start_offset: int
    end_offset: int


@dataclass(slots=True, frozen=True)
class Document:
    document_id: str
    source: str
    file_name: str
    title: str
    document_type: str
    text: str
    content_sha256: str
    size_bytes: int
    word_count: int
    page_count: int | None = None
    page_spans: tuple[PageSpan, ...] = ()


@dataclass(slots=True, frozen=True)
class SkippedDocument:
    source: str
    reason: str


@dataclass(slots=True, frozen=True)
class Corpus:
    root: Path
    documents: tuple[Document, ...]
    skipped: tuple[SkippedDocument, ...]


@dataclass(slots=True, frozen=True)
class Chunk:
    chunk_id: str
    document_id: str
    strategy: StrategyName
    source: str
    file_name: str
    title: str
    section: str
    document_type: str
    chunk_index: int
    start_offset: int
    end_offset: int
    page_number: int | None
    word_count: int
    char_count: int
    text: str
    metadata: dict[str, Any] = field(default_factory=dict)


@dataclass(slots=True, frozen=True)
class EmbeddedChunk:
    chunk: Chunk
    vector: tuple[float, ...]
    vector_norm: float


@dataclass(slots=True, frozen=True)
class BuildConfig:
    corpus_root: Path
    fixed_size_words: int = 220
    fixed_overlap_words: int = 40
    structural_max_words: int = 320
    structural_overlap_words: int = 30
    embedding_model: str = "embeddinggemma"
    embedding_batch_size: int = 16

    def validate(self) -> None:
        if self.fixed_size_words <= self.fixed_overlap_words:
            raise ValueError("fixed_size_words must be larger than fixed_overlap_words")
        if self.fixed_overlap_words < 0 or self.structural_overlap_words < 0:
            raise ValueError("overlap values cannot be negative")
        if self.structural_max_words <= self.structural_overlap_words:
            raise ValueError("structural_max_words must be larger than structural_overlap_words")
        if self.embedding_batch_size <= 0:
            raise ValueError("embedding_batch_size must be positive")


class StrategyMetrics(BaseModel):
    strategy: str
    chunk_count: int
    min_words: int
    mean_words: float
    median_words: float
    p95_words: float
    max_words: int
    text_words_with_overlap: int
    unique_sections: int
    recall_at_3: float = 0.0
    mrr: float = 0.0
    top1_accuracy: float = 0.0


class BuildIndexResponse(BaseModel):
    run_id: str
    status: str
    corpus_root: str
    document_count: int
    skipped_count: int
    total_words: int
    estimated_pages: float
    embedding_model: str
    embedding_dimension: int
    fixed: StrategyMetrics
    structural: StrategyMetrics
    duration_seconds: float
    embedding_seconds: float
    database_path: str
    report_path: str
    manifest_path: str
    preview_path: str


class IndexSummaryResponse(BaseModel):
    available: bool
    message: str
    latest: BuildIndexResponse | None = None


class ChunkPreview(BaseModel):
    chunk_id: str
    strategy: str
    source: str
    file_name: str
    title: str
    section: str
    chunk_index: int
    start_offset: int
    end_offset: int
    word_count: int
    char_count: int
    text: str


class ChunkPreviewResponse(BaseModel):
    strategy: str
    chunks: list[ChunkPreview] = Field(default_factory=list)


class IndexSourceSummary(BaseModel):
    source: str
    title: str
    fixed_chunk_count: int
    structural_chunk_count: int


class IndexSourceListResponse(BaseModel):
    sources: list[IndexSourceSummary] = Field(default_factory=list)


class RetrievalHit(BaseModel):
    rank: int | None = None
    candidate_rank: int
    score: float
    similarity_score: float
    lexical_score: float = 0.0
    metadata_score: float = 0.0
    passed_threshold: bool = True
    filter_reason: str | None = None
    chunk_id: str
    strategy: str
    source: str
    file_name: str
    title: str
    section: str
    chunk_index: int
    start_offset: int
    end_offset: int
    word_count: int
    text: str


class SearchIndexResponse(BaseModel):
    query: str
    original_query: str
    retrieval_query: str
    retrieval_mode: Literal["basic", "enhanced"]
    strategy: str
    candidate_k: int
    top_k: int
    similarity_threshold: float | None = None
    run_id: str
    embedding_model: str
    embedding_dimension: int
    candidate_count: int
    post_threshold_count: int
    filtered_count: int
    hits: list[RetrievalHit] = Field(default_factory=list)
    filtered_out: list[RetrievalHit] = Field(default_factory=list)


@dataclass(slots=True, frozen=True)
class SimilarityHit:
    candidate_rank: int
    similarity_score: float
    chunk_id: str
    strategy: str
    source: str
    file_name: str
    title: str
    section: str
    chunk_index: int
    start_offset: int
    end_offset: int
    word_count: int
    text: str
