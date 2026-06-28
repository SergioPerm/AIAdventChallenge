from __future__ import annotations

import logging
import os
import re
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .models import SearchResponse
from .search_client import WikipediaSearchClient

_LANGUAGE_PATTERN = re.compile(r"^[a-z]{2,12}(?:-[a-z0-9]{2,8})*$")
logger = logging.getLogger(__name__)

mcp = FastMCP(
    "AIAdvent Research MCP",
    instructions=(
        "Provide external factual research. Use search only when the user's request needs "
        "information that is not already present in the conversation. Return the complete "
        "result so the agent can pass it to tools owned by other MCP servers."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("RESEARCH_MCP_PORT", "8000")),
    stateless_http=True,
    json_response=True,
)

_search_client = WikipediaSearchClient(
    timeout=float(os.getenv("WIKIPEDIA_HTTP_TIMEOUT_SECONDS", "15"))
)


@mcp.tool(
    name="search",
    description=(
        "Search Wikipedia for external factual information. Call this only when the user's "
        "request requires research. The result contains the query, extracts, and source URLs. "
        "For comparisons, call this once for each distinct topic and pass every complete result "
        "to an appropriate document-processing tool."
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
