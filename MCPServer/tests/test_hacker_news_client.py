import json

import httpx
import pytest

from tech_radar_mcp_server.hacker_news_client import (
    HackerNewsClient,
    HackerNewsClientError,
)


@pytest.mark.asyncio
async def test_client_reads_story_lists_and_decodes_story() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/topstories.json"):
            return httpx.Response(200, json=[101, 102, 103])
        if request.url.path.endswith("/item/101.json"):
            return httpx.Response(
                200,
                json={
                    "id": 101,
                    "type": "story",
                    "title": "Swift concurrency update",
                    "url": "https://example.com/swift",
                    "by": "tester",
                    "time": 1_750_000_000,
                    "score": 42,
                    "descendants": 7,
                },
            )
        return httpx.Response(404)

    client = HackerNewsClient(
        transport=httpx.MockTransport(handler),
        retry_delays=(),
    )
    try:
        assert await client.get_story_ids("topstories", 2) == [101, 102]
        story = await client.get_story(101)
        assert story is not None
        assert story.title == "Swift concurrency update"
        assert story.comment_count == 7
    finally:
        await client.close()


@pytest.mark.asyncio
async def test_client_reports_invalid_json_without_leaking_payload() -> None:
    client = HackerNewsClient(
        transport=httpx.MockTransport(
            lambda _: httpx.Response(200, content=b"not-json")
        ),
        retry_delays=(),
    )
    try:
        with pytest.raises(HackerNewsClientError, match="invalid JSON"):
            await client.get_story_ids("topstories", 10)
    finally:
        await client.close()


@pytest.mark.asyncio
async def test_batch_keeps_successful_items_when_one_item_fails() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        story_id = int(request.url.path.split("/")[-1].removesuffix(".json"))
        if story_id == 2:
            return httpx.Response(500, json={"error": "temporary"})
        return httpx.Response(200, json={"id": story_id, "type": "story", "title": "MCP", "score": 1})

    client = HackerNewsClient(
        transport=httpx.MockTransport(handler),
        retry_delays=(),
    )
    try:
        stories, failed = await client.get_stories([1, 2])
        assert [story.hn_id for story in stories] == [1]
        assert failed == [2]
    finally:
        await client.close()
