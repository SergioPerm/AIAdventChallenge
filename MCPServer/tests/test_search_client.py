from __future__ import annotations

import httpx
import pytest

from research_pipeline_mcp_server.search_client import (
    WikipediaSearchClient,
    WikipediaSearchError,
)


@pytest.mark.asyncio
async def test_search_returns_ordered_extracts_and_urls() -> None:
    async def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.host == "ru.wikipedia.org"
        assert request.url.params["generator"] == "search"
        assert request.url.params["gsrsearch"] == "Swift Concurrency"
        return httpx.Response(
            200,
            json={
                "query": {
                    "pages": [
                        {
                            "index": 2,
                            "title": "Structured concurrency",
                            "extract": "  Structured   concurrency groups related tasks. ",
                        },
                        {
                            "index": 1,
                            "title": "Swift",
                            "extract": "Swift supports async and await.",
                            "fullurl": "https://ru.wikipedia.org/wiki/Swift",
                        },
                    ]
                }
            },
        )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as http_client:
        result = await WikipediaSearchClient(http_client=http_client).search(
            "Swift Concurrency",
            limit=5,
            language="ru",
        )

    assert result.result_count == 2
    assert [item.title for item in result.results] == ["Swift", "Structured concurrency"]
    assert result.results[1].extract == "Structured concurrency groups related tasks."
    assert result.results[1].url.endswith("/Structured_concurrency")


@pytest.mark.asyncio
async def test_search_accepts_empty_results() -> None:
    transport = httpx.MockTransport(
        lambda _: httpx.Response(200, json={"batchcomplete": True})
    )
    async with httpx.AsyncClient(transport=transport) as http_client:
        result = await WikipediaSearchClient(http_client=http_client).search(
            "no result",
            limit=3,
            language="en",
        )

    assert result.result_count == 0
    assert result.results == []


@pytest.mark.asyncio
async def test_search_wraps_http_errors() -> None:
    transport = httpx.MockTransport(lambda _: httpx.Response(503))
    async with httpx.AsyncClient(transport=transport) as http_client:
        with pytest.raises(WikipediaSearchError, match="Wikipedia search failed"):
            await WikipediaSearchClient(http_client=http_client).search(
                "Swift",
                limit=1,
                language="en",
            )


@pytest.mark.asyncio
async def test_search_rejects_malformed_response() -> None:
    transport = httpx.MockTransport(
        lambda _: httpx.Response(200, json={"query": {"pages": "invalid"}})
    )
    async with httpx.AsyncClient(transport=transport) as http_client:
        with pytest.raises(WikipediaSearchError, match="unexpected response format"):
            await WikipediaSearchClient(http_client=http_client).search(
                "Swift",
                limit=1,
                language="en",
            )
