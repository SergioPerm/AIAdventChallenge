from __future__ import annotations

import os
import re
from typing import Annotated

from dotenv import load_dotenv
from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .github_client import GitHubClient
from .models import RepositorySummary

load_dotenv()

_GITHUB_NAME_PATTERN = re.compile(r"^[A-Za-z0-9_.-]+$")

mcp = FastMCP(
    "AIAdvent GitHub MCP",
    instructions=(
        "Read current GitHub repository metadata when users ask about a repository. "
        "This server exposes read-only tools and never modifies GitHub data."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("MCP_PORT", "8000")),
    stateless_http=True,
    json_response=True,
)


def _validated_github_name(value: str, field_name: str) -> str:
    normalized = value.strip()
    if not normalized:
        raise ValueError(f"{field_name} must not be empty.")
    if not _GITHUB_NAME_PATTERN.fullmatch(normalized):
        raise ValueError(
            f"{field_name} contains unsupported characters. "
            "Use letters, numbers, dots, underscores, or hyphens."
        )
    return normalized


@mcp.tool(
    name="get_repository_summary",
    description=(
        "Returns current public information and activity summary for a GitHub repository. "
        "Use it when the user asks about a repository, its popularity, language, "
        "open issues, default branch, license, archive status, or last update."
    ),
)
async def get_repository_summary(
    owner: Annotated[
        str,
        Field(
            min_length=1,
            max_length=100,
            description="GitHub user or organization, for example swiftlang",
        ),
    ],
    repository: Annotated[
        str,
        Field(
            min_length=1,
            max_length=100,
            description="GitHub repository name, for example swift",
        ),
    ],
) -> RepositorySummary:
    """Get a structured, current summary of one GitHub repository."""

    normalized_owner = _validated_github_name(owner, "owner")
    normalized_repository = _validated_github_name(repository, "repository")
    client = GitHubClient(token=os.getenv("GITHUB_TOKEN", ""))
    return await client.get_repository_summary(
        owner=normalized_owner,
        repository=normalized_repository,
    )


def main() -> None:
    mcp.run(transport="streamable-http")


if __name__ == "__main__":
    main()

