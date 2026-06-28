from __future__ import annotations

import asyncio
from collections.abc import Mapping
from datetime import datetime, timezone
from typing import Any

import httpx

from .models import HackerNewsStory


class HackerNewsClientError(RuntimeError):
    """A safe, user-facing error raised while reading Hacker News."""


class HackerNewsClient:
    def __init__(
        self,
        *,
        base_url: str = "https://hacker-news.firebaseio.com/v0",
        transport: httpx.AsyncBaseTransport | None = None,
        timeout: float = 15.0,
        max_concurrency: int = 10,
        retry_delays: tuple[float, ...] = (0.25, 0.75),
    ) -> None:
        self._client = httpx.AsyncClient(
            base_url=base_url.rstrip("/"),
            timeout=timeout,
            transport=transport,
            headers={"User-Agent": "AIAdvent-Tech-Radar-MCP/0.1"},
        )
        self._semaphore = asyncio.Semaphore(max_concurrency)
        self._retry_delays = retry_delays

    async def close(self) -> None:
        await self._client.aclose()

    async def get_story_ids(self, list_name: str, limit: int) -> list[int]:
        if list_name not in {"topstories", "newstories"}:
            raise ValueError(f"Unsupported Hacker News list: {list_name}")
        payload = await self._get_json(f"/{list_name}.json")
        if not isinstance(payload, list) or not all(isinstance(value, int) for value in payload):
            raise HackerNewsClientError(f"Hacker News returned an invalid {list_name} list.")
        return payload[:limit]

    async def get_story(self, story_id: int) -> HackerNewsStory | None:
        payload = await self._get_json(f"/item/{story_id}.json")
        if payload is None:
            return None
        if not isinstance(payload, Mapping):
            raise HackerNewsClientError(f"Hacker News item {story_id} has an invalid format.")
        return self._decode_story(payload, expected_id=story_id)

    async def get_stories(self, story_ids: list[int]) -> tuple[list[HackerNewsStory], list[int]]:
        stories: list[HackerNewsStory] = []
        failed_ids: list[int] = []

        async def fetch(story_id: int) -> None:
            async with self._semaphore:
                try:
                    story = await self.get_story(story_id)
                except HackerNewsClientError:
                    failed_ids.append(story_id)
                    return
                if story is not None:
                    stories.append(story)

        await asyncio.gather(*(fetch(story_id) for story_id in story_ids))
        stories.sort(key=lambda story: story.hn_id)
        failed_ids.sort()
        return stories, failed_ids

    async def _get_json(self, path: str) -> Any:
        attempts = len(self._retry_delays) + 1
        for attempt in range(attempts):
            try:
                response = await self._client.get(path)
                if response.status_code == 429 or response.status_code >= 500:
                    raise httpx.HTTPStatusError(
                        f"HTTP {response.status_code}",
                        request=response.request,
                        response=response,
                    )
                response.raise_for_status()
                return response.json()
            except (httpx.TimeoutException, httpx.TransportError, httpx.HTTPStatusError) as error:
                if attempt < len(self._retry_delays):
                    await asyncio.sleep(self._retry_delays[attempt])
                    continue
                status = getattr(getattr(error, "response", None), "status_code", None)
                suffix = f" HTTP {status}." if status is not None else "."
                raise HackerNewsClientError(f"Hacker News API request failed{suffix}") from error
            except ValueError as error:
                raise HackerNewsClientError("Hacker News API returned invalid JSON.") from error
        raise AssertionError("Unreachable retry state")

    @staticmethod
    def _decode_story(payload: Mapping[str, Any], *, expected_id: int) -> HackerNewsStory:
        try:
            story_id = int(payload["id"])
            if story_id != expected_id:
                raise ValueError("Unexpected item id")
            timestamp = payload.get("time")
            published_at = (
                datetime.fromtimestamp(int(timestamp), tz=timezone.utc)
                if timestamp is not None
                else None
            )
            return HackerNewsStory(
                hn_id=story_id,
                story_type=str(payload.get("type", "story")),
                title=str(payload["title"]) if payload.get("title") is not None else None,
                url=str(payload["url"]) if payload.get("url") is not None else None,
                author=str(payload["by"]) if payload.get("by") is not None else None,
                published_at=published_at,
                score=max(int(payload.get("score", 0)), 0),
                comment_count=max(int(payload.get("descendants", 0)), 0),
                is_deleted=bool(payload.get("deleted", False)),
                is_dead=bool(payload.get("dead", False)),
            )
        except (KeyError, TypeError, ValueError) as error:
            raise HackerNewsClientError(
                f"Hacker News item {expected_id} is missing required fields."
            ) from error
