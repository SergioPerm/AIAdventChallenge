from __future__ import annotations

import pytest

from research_pipeline_mcp_server.models import SearchResponse
from research_pipeline_mcp_server.server import mcp, search


@pytest.mark.asyncio
async def test_server_registers_exactly_three_independent_tools() -> None:
    tools = await mcp.list_tools()
    tools_by_name = {tool.name: tool for tool in tools}

    assert set(tools_by_name) == {"search", "summarize", "save_to_file"}
    assert set(tools_by_name["search"].inputSchema["required"]) == {"query"}
    assert set(tools_by_name["summarize"].inputSchema["required"]) == {"content"}
    assert set(tools_by_name["save_to_file"].inputSchema["required"]) == {"content"}


@pytest.mark.asyncio
async def test_search_normalizes_arguments(monkeypatch) -> None:
    captured: dict[str, object] = {}

    class FakeSearchClient:
        async def search(self, query: str, *, limit: int, language: str) -> SearchResponse:
            captured.update(query=query, limit=limit, language=language)
            return SearchResponse(query=query, language=language, result_count=0, results=[])

    monkeypatch.setattr(
        "research_pipeline_mcp_server.server._search_client",
        FakeSearchClient(),
    )

    result = await search("  Swift   Concurrency  ", limit=3, language="RU")

    assert result.result_count == 0
    assert captured == {"query": "Swift Concurrency", "limit": 3, "language": "ru"}


@pytest.mark.asyncio
async def test_search_rejects_invalid_language_before_network(monkeypatch) -> None:
    class FailingClient:
        async def search(self, *args, **kwargs):  # pragma: no cover
            raise AssertionError("network must not be called")

    monkeypatch.setattr(
        "research_pipeline_mcp_server.server._search_client",
        FailingClient(),
    )

    with pytest.raises(ValueError, match="language code"):
        await search("Swift", language="../en")
