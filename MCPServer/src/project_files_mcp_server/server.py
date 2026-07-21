from __future__ import annotations

import os
from pathlib import Path
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .file_store import ProjectFileStore
from .models import (
    GeneratedMarkdownWriteResponse,
    ProjectFileListResponse,
    ProjectFileReadResponse,
    ProjectTextSearchResponse,
)


def _default_project_root() -> Path:
    return Path(__file__).resolve().parents[3]


def _store() -> ProjectFileStore:
    root = Path(os.getenv("PROJECT_FILE_MCP_ROOT", str(_default_project_root())))
    return ProjectFileStore(root)


mcp = FastMCP(
    "AIAdvent Project File MCP",
    instructions=(
        "Work from a high-level project goal. Discover relevant files with list_project_files or "
        "search_project_text before reading them. Read-only tools operate on approved text files under "
        "the configured project root. write_generated_markdown is the only write tool and may create or "
        "update Markdown only below docs/generated/. Never access secrets, Git internals, dependencies, "
        "or build artifacts."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("PROJECT_FILES_MCP_PORT", "8006")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(name="list_project_files", description="List approved text files below an optional project-relative directory.")
def list_project_files(
    path_prefix: Annotated[str | None, Field(default=None, max_length=1_000)] = None,
    limit: Annotated[int, Field(default=120, ge=1, le=500)] = 120,
) -> ProjectFileListResponse:
    return _store().list_files(path_prefix, limit=limit)


@mcp.tool(name="search_project_text", description="Search literal text across approved project files and return path, line, and snippet matches.")
def search_project_text(
    query: Annotated[str, Field(min_length=1, max_length=500)],
    path_prefix: Annotated[str | None, Field(default=None, max_length=1_000)] = None,
    limit: Annotated[int, Field(default=40, ge=1, le=100)] = 40,
) -> ProjectTextSearchResponse:
    return _store().search_text(query, path_prefix, limit=limit)


@mcp.tool(name="read_project_file", description="Read one approved project-relative text file after it has been discovered by search or listing.")
def read_project_file(
    path: Annotated[str, Field(min_length=1, max_length=1_000)],
) -> ProjectFileReadResponse:
    return _store().read_file(path)


@mcp.tool(name="write_generated_markdown", description="Create or update a generated Markdown report only under docs/generated/. The response contains a unified diff and SHA-256.")
def write_generated_markdown(
    path: Annotated[str, Field(min_length=1, max_length=1_000, description="Must be docs/generated/<name>.md")],
    content: Annotated[str, Field(min_length=1, max_length=50_000)],
) -> GeneratedMarkdownWriteResponse:
    return _store().write_generated_markdown(path, content)


application = mcp.streamable_http_app()


def main() -> None:
    import uvicorn

    uvicorn.run(application, host=mcp.settings.host, port=mcp.settings.port, log_level=mcp.settings.log_level.lower())


if __name__ == "__main__":
    main()
