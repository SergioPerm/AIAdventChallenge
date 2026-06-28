from __future__ import annotations

import logging
import os
from pathlib import Path
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .file_store import MarkdownFileStore
from .models import ReadFileResponse, SavedFileResponse, VerifiedFileResponse

logger = logging.getLogger(__name__)

mcp = FastMCP(
    "AIAdvent Workspace MCP",
    instructions=(
        "Read and write Markdown files only inside the configured workspace directory. Save only "
        "when the user explicitly requests persistence. When verification is requested after a "
        "save, use the exact filename returned by save_markdown because collisions may add a suffix."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("WORKSPACE_MCP_PORT", "8002")),
    stateless_http=True,
    json_response=True,
)

_file_store = MarkdownFileStore(Path(os.getenv("MCP_OUTPUT_DIR", "./output")))


@mcp.tool(
    name="save_markdown",
    description=(
        "Save supplied Markdown inside the sandboxed workspace. Call this only when the user "
        "explicitly asks to save or write a file. Pass exact Markdown produced upstream. The "
        "response contains the actual collision-safe filename, path, byte count, and SHA-256."
    ),
)
async def save_markdown(
    content: Annotated[
        str,
        Field(min_length=1, max_length=50_000, description="Markdown content to save"),
    ],
    filename: Annotated[
        str | None,
        Field(default=None, max_length=120, description="Optional filename; .md is added automatically"),
    ] = None,
) -> SavedFileResponse:
    logger.info("MCP tool save_markdown: input_chars=%d", len(content))
    result = _file_store.save(content, filename)
    logger.info("MCP tool save_markdown completed: filename=%s", result.filename)
    return result


@mcp.tool(
    name="read_file",
    description=(
        "Read a Markdown file from the sandboxed workspace. Call this only when the user asks to "
        "inspect existing saved content. Use an exact filename previously returned by a workspace tool."
    ),
)
async def read_file(
    filename: Annotated[
        str,
        Field(min_length=1, max_length=120, description="Exact workspace filename to read"),
    ],
) -> ReadFileResponse:
    logger.info("MCP tool read_file: filename=%s", filename)
    return _file_store.read(filename)


@mcp.tool(
    name="verify_file",
    description=(
        "Verify that a workspace file exists and return its byte count and SHA-256. Call this after "
        "save_markdown only when the user asks to verify the write. Always pass the actual filename "
        "returned by save_markdown, not the originally requested filename."
    ),
)
async def verify_file(
    filename: Annotated[
        str,
        Field(min_length=1, max_length=120, description="Exact workspace filename to verify"),
    ],
) -> VerifiedFileResponse:
    logger.info("MCP tool verify_file: filename=%s", filename)
    return _file_store.verify(filename)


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
