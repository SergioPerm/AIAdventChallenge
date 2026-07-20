from __future__ import annotations

import logging
import os
import subprocess
from pathlib import Path

from mcp.server.fastmcp import FastMCP

from .models import GitBranchResponse, PullRequestReviewContextResponse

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


def _run_git(root: Path, arguments: list[str]) -> str:
    completed = subprocess.run(
        ["git", "-C", str(root), *arguments],
        check=False,
        capture_output=True,
        text=True,
        timeout=10,
    )
    if completed.returncode != 0:
        details = completed.stderr.strip() or "Git command failed."
        raise RuntimeError(f"Unable to read review context for {root}: {details}")
    return completed.stdout


def _resolve_base_ref(root: Path) -> str:
    for candidate in ("origin/main", "main", "origin/master", "master"):
        completed = subprocess.run(
            ["git", "-C", str(root), "rev-parse", "--verify", "--quiet", candidate],
            check=False,
            capture_output=True,
            text=True,
            timeout=5,
        )
        if completed.returncode == 0:
            return candidate
    raise RuntimeError(
        "Unable to find a base branch. Fetch origin/main or create a local main branch first."
    )


@mcp.tool(
    name="get_pull_request_review_context",
    description=(
        "Return the current branch's changed files and unified diff against the local main base. "
        "Read-only: use it to prepare a local AI review; it never executes changed code."
    ),
)
async def get_pull_request_review_context() -> PullRequestReviewContextResponse:
    root = _project_root()
    if not root.is_dir():
        raise ValueError(f"Configured project root does not exist: {root}")

    branch = _run_git(root, ["branch", "--show-current"]).strip()
    if not branch:
        raise RuntimeError(f"Repository at {root} is in detached HEAD state.")
    base_ref = _resolve_base_ref(root)
    merge_base = _run_git(root, ["merge-base", "HEAD", base_ref]).strip()
    changed_files = [
        path for path in _run_git(root, ["diff", "--name-only", merge_base, "HEAD"]).splitlines() if path
    ]
    diff = _run_git(root, ["diff", "--find-renames", "--unified=30", merge_base, "HEAD"])
    # Keep the local model responsive while still reporting that the review saw a truncated diff.
    maximum_diff_characters = 18_000
    diff_truncated = len(diff) > maximum_diff_characters
    if diff_truncated:
        diff = diff[:maximum_diff_characters] + "\n\n[diff truncated by Project MCP]"

    logger.info(
        "MCP tool get_pull_request_review_context: root=%s branch=%s files=%d truncated=%s",
        root,
        branch,
        len(changed_files),
        diff_truncated,
    )
    return PullRequestReviewContextResponse(
        root=str(root),
        branch=branch,
        base_ref=base_ref,
        changed_files=changed_files,
        diff=diff,
        diff_truncated=diff_truncated,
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
