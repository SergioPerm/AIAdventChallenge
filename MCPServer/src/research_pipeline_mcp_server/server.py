from __future__ import annotations

import logging
import os
import re
from pathlib import Path
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .file_store import MarkdownFileStore
from .models import SavedFileResponse, SearchResponse, SummaryResponse
from .search_client import WikipediaSearchClient
from .summarizer import summarize_content

_LANGUAGE_PATTERN = re.compile(r"^[a-z]{2,12}(?:-[a-z0-9]{2,8})*$")
logger = logging.getLogger(__name__)

mcp = FastMCP(
    "AIAdvent Research Notes MCP",
    instructions=(
        "Provide independent research tools that the model may compose according to the user's "
        "request. Use search only when external information is needed. Use summarize when the "
        "user asks to condense or structure content. Use save_to_file only when the user explicitly "
        "asks to save something. For a combined request, pass each tool's result into the next "
        "tool instead of inventing missing data. Never save a file without explicit user intent."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("MCP_PORT", "8000")),
    stateless_http=True,
    json_response=True,
)

_search_client = WikipediaSearchClient(
    timeout=float(os.getenv("WIKIPEDIA_HTTP_TIMEOUT_SECONDS", "15"))
)
_file_store = MarkdownFileStore(Path(os.getenv("MCP_OUTPUT_DIR", "./output")))


@mcp.tool(
    name="search",
    description=(
        "Search Wikipedia for external factual information. Call this only when the user's request "
        "requires finding information. The result is JSON with titles, plain-text extracts, and "
        "source URLs. If the user also asks for a summary or a saved note, pass this complete JSON "
        "result to summarize next."
    ),
)
async def search(
    query: Annotated[
        str,
        Field(min_length=1, max_length=200, description="Topic or question to search for"),
    ],
    limit: Annotated[
        int,
        Field(default=5, ge=1, le=10, description="Maximum number of Wikipedia pages"),
    ] = 5,
    language: Annotated[
        str,
        Field(default="en", min_length=2, max_length=24, description="Wikipedia language code"),
    ] = "en",
) -> SearchResponse:
    normalized_query = " ".join(query.split())
    normalized_language = language.strip().lower()
    if not _LANGUAGE_PATTERN.fullmatch(normalized_language):
        raise ValueError("language must be a valid Wikipedia language code, for example en or ru")
    logger.info("MCP tool search: language=%s limit=%d", normalized_language, limit)
    result = await _search_client.search(
        normalized_query,
        limit=limit,
        language=normalized_language,
    )
    logger.info("MCP tool search completed: results=%d", result.result_count)
    return result


@mcp.tool(
    name="summarize",
    description=(
        "Create a concise structured Markdown note from supplied text or from the complete JSON "
        "returned by search. Call this when the user asks to summarize, condense, or structure "
        "content. Preserve source links. If the user also asked to save the result, pass the "
        "returned markdown field to save_to_file next."
    ),
)
async def summarize(
    content: Annotated[
        str,
        Field(min_length=1, max_length=30000, description="Text or complete JSON result from search"),
    ],
    max_points: Annotated[
        int,
        Field(default=5, ge=1, le=10, description="Maximum number of key points"),
    ] = 5,
    title: Annotated[
        str | None,
        Field(default=None, max_length=200, description="Optional title for plain-text content"),
    ] = None,
) -> SummaryResponse:
    logger.info("MCP tool summarize: input_chars=%d max_points=%d", len(content), max_points)
    result = summarize_content(content, max_points=max_points, requested_title=title)
    logger.info(
        "MCP tool summarize completed: points=%d sources=%d",
        len(result.key_points),
        len(result.sources),
    )
    return result


@mcp.tool(
    name="save_to_file",
    description=(
        "Save supplied Markdown content as a local note. Call this only when the user explicitly "
        "asks to save or write a file. For a research pipeline, pass the exact markdown field "
        "returned by summarize. Files are restricted to the server output directory."
    ),
)
async def save_to_file(
    content: Annotated[
        str,
        Field(min_length=1, max_length=50000, description="Markdown content to save"),
    ],
    filename: Annotated[
        str | None,
        Field(default=None, max_length=120, description="Optional filename; .md is added automatically"),
    ] = None,
) -> SavedFileResponse:
    logger.info("MCP tool save_to_file: input_chars=%d", len(content))
    result = _file_store.save(content, filename)
    logger.info("MCP tool save_to_file completed: filename=%s", result.filename)
    return result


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
