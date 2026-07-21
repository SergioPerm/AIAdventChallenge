from __future__ import annotations

import os
from pathlib import Path
from typing import Annotated, Literal

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .embedders import OllamaEmbeddingProvider
from .models import (
    BuildConfig,
    BuildIndexResponse,
    ChunkPreviewResponse,
    IndexSourceListResponse,
    IndexSummaryResponse,
    SearchIndexResponse,
)
from .pipeline import IndexingPipeline
from .retrieval import basic_retrieval, enhanced_retrieval
from .storage import SQLiteIndexStorage


mcp = FastMCP(
    "AIAdvent Document Indexing MCP",
    instructions=(
        "Build and inspect a local document index with fixed and structure-aware chunking. "
        "Call build_index only after the user explicitly asks to index a local folder. "
        "The tool reads supported documents below that folder and stores artifacts locally."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("INDEXING_MCP_PORT", "8003")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(
    name="build_index",
    description=(
        "Build a local SQLite document index using both fixed-size and structure-aware chunks, "
        "generate real Ollama embeddings, and write a comparison report. Use only after an "
        "explicit indexing request. The corpus path must be an existing local folder."
    ),
)
async def build_index(
    corpus_root: Annotated[
        str,
        Field(min_length=1, max_length=2_000, description="Absolute path to the local corpus folder"),
    ],
    fixed_size_words: Annotated[int, Field(default=220, ge=50, le=1_000)] = 220,
    fixed_overlap_words: Annotated[int, Field(default=40, ge=0, le=300)] = 40,
    structural_max_words: Annotated[int, Field(default=320, ge=50, le=1_500)] = 320,
    structural_overlap_words: Annotated[int, Field(default=30, ge=0, le=300)] = 30,
    embedding_model: Annotated[
        str,
        Field(default="embeddinggemma", min_length=1, max_length=200),
    ] = "embeddinggemma",
) -> BuildIndexResponse:
    embedder = OllamaEmbeddingProvider(
        model=embedding_model,
        base_url=os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434"),
    )
    try:
        return await IndexingPipeline().build(
            config=BuildConfig(
                corpus_root=Path(corpus_root),
                fixed_size_words=fixed_size_words,
                fixed_overlap_words=fixed_overlap_words,
                structural_max_words=structural_max_words,
                structural_overlap_words=structural_overlap_words,
                embedding_model=embedding_model,
            ),
            embedder=embedder,
        )
    finally:
        await embedder.close()


@mcp.tool(
    name="get_index_summary",
    description="Return metadata and chunking metrics for the latest completed local index.",
)
def get_index_summary() -> IndexSummaryResponse:
    return IndexingPipeline().summary()


@mcp.tool(
    name="inspect_chunks",
    description=(
        "Return a small text-only preview of chunks from the latest completed index. "
        "Embeddings are intentionally omitted."
    ),
)
def inspect_chunks(
    strategy: Annotated[Literal["fixed", "structural"], Field(description="Chunking strategy")],
    limit: Annotated[int, Field(default=6, ge=1, le=100)] = 6,
    source: Annotated[
        str | None,
        Field(default=None, max_length=2_000, description="Optional exact corpus-relative source path"),
    ] = None,
) -> ChunkPreviewResponse:
    database_path = IndexingPipeline().output_directory / "aiadvent-index.sqlite3"
    if not database_path.exists():
        return ChunkPreviewResponse(strategy=strategy, chunks=[])
    with SQLiteIndexStorage(database_path) as storage:
        chunks = storage.previews(strategy, limit, source=source)
    return ChunkPreviewResponse(strategy=strategy, chunks=chunks)


@mcp.tool(
    name="list_index_sources",
    description=(
        "List indexed source files with fixed and structural chunk counts for the latest "
        "completed index. Use this to select one file for a side-by-side comparison."
    ),
)
def list_index_sources(
    limit: Annotated[int, Field(default=500, ge=1, le=1_000)] = 500,
) -> IndexSourceListResponse:
    database_path = IndexingPipeline().output_directory / "aiadvent-index.sqlite3"
    if not database_path.exists():
        return IndexSourceListResponse(sources=[])
    with SQLiteIndexStorage(database_path) as storage:
        sources = storage.source_summaries(limit)
    return IndexSourceListResponse(sources=sources)


@mcp.tool(
    name="search_index",
    description=(
        "Search the latest completed local document index for chunks relevant to a question. "
        "The server embeds the question with the same Ollama model used by the index and ranks "
        "stored normalized vectors by cosine similarity. Results prefer distinct source files "
        "before adding more chunks from a source already selected."
    ),
)
async def search_index(
    question: Annotated[
        str,
        Field(min_length=1, max_length=8_000, description="Question to retrieve context for"),
    ],
    original_question: Annotated[
        str | None,
        Field(
            default=None,
            max_length=8_000,
            description="Original user question before optional query rewrite",
        ),
    ] = None,
    retrieval_mode: Annotated[
        Literal["basic", "enhanced"],
        Field(default="basic", description="Basic cosine retrieval or enhanced reranking"),
    ] = "basic",
    strategy: Annotated[
        Literal["fixed", "structural"],
        Field(default="fixed", description="Chunking strategy to search"),
    ] = "fixed",
    candidate_k: Annotated[int, Field(default=4, ge=1, le=50)] = 4,
    top_k: Annotated[int, Field(default=4, ge=1, le=12)] = 4,
    similarity_threshold: Annotated[float, Field(default=0.40, ge=-1.0, le=1.0)] = 0.40,
    source_prefix: Annotated[
        str | None,
        Field(
            default=None,
            max_length=2_000,
            description="Optional corpus-relative path prefix that restricts retrieval to one knowledge base",
        ),
    ] = None,
) -> SearchIndexResponse:
    normalized_question = " ".join(question.split())
    if not normalized_question:
        raise ValueError("question cannot contain only whitespace")
    normalized_original = " ".join((original_question or question).split())
    if candidate_k < top_k:
        raise ValueError("candidate_k must be greater than or equal to top_k")
    normalized_source_prefix = None
    if source_prefix is not None:
        normalized_source_prefix = source_prefix.strip().replace("\\", "/")
        if not normalized_source_prefix:
            raise ValueError("source_prefix cannot be blank when provided")
        if normalized_source_prefix.startswith("/") or ".." in normalized_source_prefix.split("/"):
            raise ValueError("source_prefix must be a corpus-relative path")
    database_path = IndexingPipeline().output_directory / "aiadvent-index.sqlite3"
    if not database_path.exists():
        raise ValueError("No document index exists. Build the index before using RAG.")

    with SQLiteIndexStorage(database_path) as storage:
        config = storage.latest_embedding_config()
    if config is None:
        raise ValueError("No completed document index exists. Build the index before using RAG.")
    run_id, embedding_model, embedding_dimension = config

    embedder = OllamaEmbeddingProvider(
        model=embedding_model,
        base_url=os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434"),
    )
    try:
        await embedder.health_check()
        query_vector = (await embedder.embed_batch([normalized_question]))[0]
    finally:
        await embedder.close()

    with SQLiteIndexStorage(database_path) as storage:
        candidates = storage.similarity_search(
            strategy=strategy,
            query_vector=query_vector,
            limit=candidate_k,
            source_prefix=normalized_source_prefix,
        )
    if not candidates:
        raise ValueError(f"The latest index has no chunks for strategy '{strategy}'.")

    if retrieval_mode == "enhanced":
        hits, filtered_out, post_threshold_count = enhanced_retrieval(
            candidates,
            retrieval_query=normalized_question,
            similarity_threshold=similarity_threshold,
            top_k=top_k,
        )
        response_threshold: float | None = similarity_threshold
    else:
        hits, filtered_out = basic_retrieval(candidates, top_k=top_k)
        post_threshold_count = len(candidates)
        response_threshold = None

    return SearchIndexResponse(
        query=normalized_question,
        original_query=normalized_original,
        retrieval_query=normalized_question,
        retrieval_mode=retrieval_mode,
        strategy=strategy,
        candidate_k=candidate_k,
        top_k=top_k,
        similarity_threshold=response_threshold,
        run_id=run_id,
        embedding_model=embedding_model,
        embedding_dimension=embedding_dimension,
        candidate_count=len(candidates),
        post_threshold_count=post_threshold_count,
        filtered_count=len(filtered_out),
        hits=hits,
        filtered_out=filtered_out,
    )


application = mcp.streamable_http_app()


def main() -> None:
    import uvicorn

    uvicorn.run(
        application,
        host=mcp.settings.host,
        port=mcp.settings.port,
        log_level=mcp.settings.log_level.lower(),
    )


if __name__ == "__main__":
    main()
