from __future__ import annotations

import logging
import os
import subprocess
from pathlib import Path

from mcp.server.fastmcp import FastMCP

from .models import GitBranchResponse

logger = logging.getLogger(__name__)


def _default_project_root() -> Path:
    # MCPServer/src/project_mcp_server/server.py -> repository root.
    return Path(__file__).resolve().parents[3]


def _project_root() -> Path:
    return Path(os.getenv("PROJECT_MCP_ROOT", str(_default_project_root()))).expanduser().resolve()


mcp = FastMCP(
    "AIAdvent Project MCP",
    instructions=(
        "Expose read-only context about the configured AIAdvent Git repository. "
        "Never change Git state or execute a user-supplied command."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("PROJECT_MCP_PORT", "8004")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(
    name="get_git_branch",
    description=(
        "Return the current Git branch for the configured project. This is read-only project "
        "context; use it when reporting the state of the repository."
    ),
)
async def get_git_branch() -> GitBranchResponse:
    root = _project_root()
    if not root.is_dir():
        raise ValueError(f"Configured project root does not exist: {root}")

    completed = subprocess.run(
        ["git", "-C", str(root), "branch", "--show-current"],
        check=False,
        capture_output=True,
        text=True,
        timeout=5,
    )
    if completed.returncode != 0:
        details = completed.stderr.strip() or "Git did not return a branch."
        raise RuntimeError(f"Unable to read Git branch for {root}: {details}")

    branch = completed.stdout.strip()
    if not branch:
        raise RuntimeError(f"Repository at {root} is in detached HEAD state.")

    logger.info("MCP tool get_git_branch: root=%s branch=%s", root, branch)
    return GitBranchResponse(root=str(root), branch=branch)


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
