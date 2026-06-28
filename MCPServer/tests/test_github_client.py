import httpx
import pytest

from github_mcp_server.github_client import GitHubClient, GitHubClientError


def repository_payload() -> dict:
    return {
        "full_name": "swiftlang/swift",
        "description": "The Swift Programming Language",
        "html_url": "https://github.com/swiftlang/swift",
        "stargazers_count": 69000,
        "forks_count": 10400,
        "open_issues_count": 7800,
        "language": "C++",
        "default_branch": "main",
        "license": {"spdx_id": "Apache-2.0"},
        "archived": False,
        "updated_at": "2026-06-28T10:00:00Z",
    }


@pytest.mark.asyncio
async def test_get_repository_summary_maps_github_response() -> None:
    async def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.path == "/repos/swiftlang/swift"
        assert request.headers["Authorization"] == "Bearer test-token"
        return httpx.Response(200, json=repository_payload())

    client = GitHubClient(
        token="test-token",
        base_url="https://example.test",
        transport=httpx.MockTransport(handler),
    )

    result = await client.get_repository_summary("swiftlang", "swift")

    assert result.full_name == "swiftlang/swift"
    assert result.stars == 69000
    assert result.license == "Apache-2.0"
    assert result.is_archived is False


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("status", "message"),
    [
        (401, "rejected GITHUB_TOKEN"),
        (404, "was not found"),
    ],
)
async def test_get_repository_summary_maps_github_errors(
    status: int,
    message: str,
) -> None:
    transport = httpx.MockTransport(
        lambda _: httpx.Response(status, json={"message": "error"})
    )
    client = GitHubClient(
        token="test-token",
        base_url="https://example.test",
        transport=transport,
    )

    with pytest.raises(GitHubClientError, match=message):
        await client.get_repository_summary("swiftlang", "missing")


def test_token_is_required() -> None:
    with pytest.raises(GitHubClientError, match="GITHUB_TOKEN is missing"):
        GitHubClient(token="  ")

