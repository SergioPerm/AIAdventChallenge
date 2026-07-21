from __future__ import annotations

import os
from pathlib import Path
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .models import ReleaseChecksResponse, ReleaseContextResponse, ReleaseReportWriteResponse
from .release_prep import ReleasePrepService


def _default_project_root() -> Path:
    return Path(__file__).resolve().parents[3]


def _service() -> ReleasePrepService:
    root = Path(os.getenv("RELEASE_PREP_MCP_ROOT", str(_default_project_root())))
    return ReleasePrepService(root)


mcp = FastMCP(
    "AIAdvent Release Prep MCP",
    instructions=(
        "Prepare evidence-based local release readiness reports. Collecting context and running checks "
        "use fixed read-only commands only. The only write tool saves a Markdown report under "
        "docs/generated/release-readiness-<version>.md. This server never changes Git state, uploads "
        "an app, signs a build, or publishes a release."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("RELEASE_PREP_MCP_PORT", "8007")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(name="collect_release_context", description="Collect current Git, app-version, diff, recent-commit and release-document facts for the configured local repository.")
def collect_release_context() -> ReleaseContextResponse:
    return _service().collect_release_context()


@mcp.tool(name="run_release_checks", description="Run the fixed release preflight checks: git diff whitespace check, MCP Python tests and Swift syntax parse. No user command is accepted.")
def run_release_checks() -> ReleaseChecksResponse:
    return _service().run_release_checks()


@mcp.tool(name="write_release_report", description="Save the AI-generated release-readiness Markdown report under docs/generated using the provided safe version identifier. Returns a unified diff.")
def write_release_report(
    version: Annotated[str, Field(min_length=1, max_length=64)],
    content: Annotated[str, Field(min_length=1, max_length=50_000)],
) -> ReleaseReportWriteResponse:
    return _service().write_release_report(version, content)


application = mcp.streamable_http_app()


def main() -> None:
    import uvicorn

    uvicorn.run(application, host=mcp.settings.host, port=mcp.settings.port, log_level=mcp.settings.log_level.lower())


if __name__ == "__main__":
    main()
