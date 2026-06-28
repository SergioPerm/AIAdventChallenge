from __future__ import annotations

import logging
import os
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .analyzer import compare_contents, render_report as render_document_report
from .analyzer import summarize_content
from .models import ComparisonResponse, ReportResponse, SummaryResponse

logger = logging.getLogger(__name__)

mcp = FastMCP(
    "AIAdvent Documents MCP",
    instructions=(
        "Process content supplied by the user or by another MCP server. Do not perform external "
        "research and do not write files. Use compare for multiple research results, then use "
        "render_report only when the user requests a Markdown report. Preserve source URLs."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("DOCUMENTS_MCP_PORT", "8001")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(
    name="summarize",
    description=(
        "Create a concise structured summary from supplied text or a complete research-search "
        "JSON result. Call this only when the user asks to summarize, condense, or structure one "
        "body of content. Preserve source links. This tool does not search or save files."
    ),
)
async def summarize(
    content: Annotated[
        str,
        Field(min_length=1, max_length=30_000, description="Text or complete search JSON result"),
    ],
    max_points: Annotated[
        int,
        Field(default=5, ge=1, le=10, description="Maximum number of key points"),
    ] = 5,
    title: Annotated[
        str | None,
        Field(default=None, max_length=200, description="Optional summary title"),
    ] = None,
) -> SummaryResponse:
    logger.info("MCP tool summarize: input_chars=%d max_points=%d", len(content), max_points)
    return summarize_content(content, max_points=max_points, requested_title=title)


@mcp.tool(
    name="compare",
    description=(
        "Compare two to five complete content values, usually results from separate research "
        "tool calls. Call this when the user explicitly asks to compare topics. Pass every real "
        "upstream result in contents; do not invent missing inputs. The response is structured "
        "comparison data, not a final Markdown report."
    ),
)
async def compare(
    contents: Annotated[
        list[str],
        Field(min_length=2, max_length=5, description="Complete content values to compare"),
    ],
    max_points_per_item: Annotated[
        int,
        Field(default=4, ge=1, le=8, description="Maximum points retained for each item"),
    ] = 4,
    title: Annotated[
        str | None,
        Field(default=None, max_length=200, description="Optional comparison title"),
    ] = None,
) -> ComparisonResponse:
    logger.info("MCP tool compare: items=%d", len(contents))
    return compare_contents(
        contents,
        max_points_per_item=max_points_per_item,
        requested_title=title,
    )


@mcp.tool(
    name="render_report",
    description=(
        "Render structured comparison JSON returned by compare as a Markdown report. Call this "
        "after compare only when the user asks for a report or Markdown document. Pass the complete "
        "compare result as content. This tool does not save the report."
    ),
)
async def render_report(
    content: Annotated[
        str,
        Field(min_length=1, max_length=60_000, description="Complete compare JSON or report content"),
    ],
    title: Annotated[
        str | None,
        Field(default=None, max_length=200, description="Optional report title"),
    ] = None,
) -> ReportResponse:
    logger.info("MCP tool render_report: input_chars=%d", len(content))
    return render_document_report(content, requested_title=title)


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
