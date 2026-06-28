from __future__ import annotations

from collections.abc import Mapping
from typing import Any

import httpx

from .models import RepositorySummary


class GitHubClientError(RuntimeError):
    """A user-facing error raised while reading data from GitHub."""


class GitHubClient:
    def __init__(
        self,
        token: str,
        *,
        base_url: str = "https://api.github.com",
        transport: httpx.AsyncBaseTransport | None = None,
        timeout: float = 15.0,
    ) -> None:
        normalized_token = token.strip()
        if not normalized_token:
            raise GitHubClientError(
                "GITHUB_TOKEN is missing. Copy .env.example to .env and add a read-only GitHub PAT."
            )

        self._base_url = base_url.rstrip("/")
        self._transport = transport
        self._timeout = timeout
        self._headers = {
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {normalized_token}",
            "User-Agent": "AIAdvent-GitHub-MCP/0.1",
            "X-GitHub-Api-Version": "2022-11-28",
        }

    async def get_repository_summary(
        self,
        owner: str,
        repository: str,
    ) -> RepositorySummary:
        async with httpx.AsyncClient(
            base_url=self._base_url,
            headers=self._headers,
            timeout=self._timeout,
            transport=self._transport,
        ) as client:
            try:
                response = await client.get(f"/repos/{owner}/{repository}")
            except httpx.TimeoutException as error:
                raise GitHubClientError("GitHub API request timed out.") from error
            except httpx.HTTPError as error:
                raise GitHubClientError(f"GitHub API request failed: {error}") from error

        if response.status_code == 401:
            raise GitHubClientError("GitHub rejected GITHUB_TOKEN. Check that the PAT is valid.")
        if response.status_code == 403:
            remaining = response.headers.get("X-RateLimit-Remaining")
            if remaining == "0":
                raise GitHubClientError("GitHub API rate limit has been exceeded.")
            raise GitHubClientError("GitHub denied access to this repository.")
        if response.status_code == 404:
            raise GitHubClientError(f"Repository {owner}/{repository} was not found or is not accessible.")

        try:
            response.raise_for_status()
            payload = response.json()
        except httpx.HTTPStatusError as error:
            raise GitHubClientError(
                f"GitHub API returned HTTP {response.status_code}."
            ) from error
        except ValueError as error:
            raise GitHubClientError("GitHub API returned invalid JSON.") from error

        if not isinstance(payload, Mapping):
            raise GitHubClientError("GitHub API returned an unexpected response.")

        return self._decode_repository(payload)

    @staticmethod
    def _decode_repository(payload: Mapping[str, Any]) -> RepositorySummary:
        license_payload = payload.get("license")
        license_name = (
            license_payload.get("spdx_id")
            if isinstance(license_payload, Mapping)
            else None
        )
        if license_name == "NOASSERTION":
            license_name = None

        try:
            return RepositorySummary(
                full_name=str(payload["full_name"]),
                description=payload.get("description"),
                html_url=str(payload["html_url"]),
                stars=int(payload["stargazers_count"]),
                forks=int(payload["forks_count"]),
                open_issues=int(payload["open_issues_count"]),
                primary_language=payload.get("language"),
                default_branch=str(payload["default_branch"]),
                license=license_name,
                is_archived=bool(payload["archived"]),
                updated_at=str(payload["updated_at"]),
            )
        except (KeyError, TypeError, ValueError) as error:
            raise GitHubClientError(
                "GitHub API response is missing required repository fields."
            ) from error

