from __future__ import annotations

import pytest

from documents_mcp_server.server import mcp as documents_mcp
from indexing_mcp_server.server import mcp as indexing_mcp
from indexing_mcp_server.server import search_index
from research_mcp_server.models import SearchResponse
from research_mcp_server.server import mcp as research_mcp
from research_mcp_server.server import search
from project_mcp_server.server import mcp as project_mcp
from project_files_mcp_server.server import mcp as project_files_mcp
from release_prep_mcp_server.server import mcp as release_prep_mcp
from support_mcp_server.server import mcp as support_mcp
from workspace_mcp_server.server import mcp as workspace_mcp


@pytest.mark.asyncio
async def test_servers_register_independent_tool_sets() -> None:
    research_tools = {tool.name: tool for tool in await research_mcp.list_tools()}
    document_tools = {tool.name: tool for tool in await documents_mcp.list_tools()}
    workspace_tools = {tool.name: tool for tool in await workspace_mcp.list_tools()}
    indexing_tools = {tool.name: tool for tool in await indexing_mcp.list_tools()}
    project_tools = {tool.name: tool for tool in await project_mcp.list_tools()}
    project_file_tools = {tool.name: tool for tool in await project_files_mcp.list_tools()}
    release_prep_tools = {tool.name: tool for tool in await release_prep_mcp.list_tools()}
    support_tools = {tool.name: tool for tool in await support_mcp.list_tools()}

    assert set(research_tools) == {"search"}
    assert set(document_tools) == {"summarize", "compare", "render_report"}
    assert set(workspace_tools) == {"save_markdown", "read_file", "verify_file"}
    assert set(indexing_tools) == {
        "build_index",
        "get_index_summary",
        "inspect_chunks",
        "list_index_sources",
        "search_index",
    }
    assert set(project_tools) == {
        "get_git_branch",
        "get_pull_request_review_context",
    }
    assert set(support_tools) == {"get_ticket_context", "list_user_tickets"}
    assert set(project_file_tools) == {
        "list_project_files",
        "search_project_text",
        "read_project_file",
        "write_generated_markdown",
    }
    assert set(release_prep_tools) == {
        "collect_release_context",
        "run_release_checks",
        "write_release_report",
    }
    assert set(research_tools["search"].inputSchema["required"]) == {"query"}
    assert set(document_tools["compare"].inputSchema["required"]) == {"contents"}
    assert set(document_tools["render_report"].inputSchema["required"]) == {"content"}
    assert set(workspace_tools["save_markdown"].inputSchema["required"]) == {"content"}
    assert set(workspace_tools["verify_file"].inputSchema["required"]) == {"filename"}
    assert set(indexing_tools["build_index"].inputSchema["required"]) == {"corpus_root"}
    assert set(indexing_tools["inspect_chunks"].inputSchema["required"]) == {"strategy"}
    assert set(indexing_tools["search_index"].inputSchema["required"]) == {"question"}
    assert set(support_tools["get_ticket_context"].inputSchema["required"]) == {"ticket_id"}
    assert set(project_file_tools["search_project_text"].inputSchema["required"]) == {"query"}
    assert set(project_file_tools["read_project_file"].inputSchema["required"]) == {"path"}
    assert set(project_file_tools["write_generated_markdown"].inputSchema["required"]) == {"path", "content"}
    assert set(release_prep_tools["write_release_report"].inputSchema["required"]) == {"version", "content"}


@pytest.mark.asyncio
async def test_search_normalizes_arguments(monkeypatch) -> None:
    captured: dict[str, object] = {}

    class FakeSearchClient:
        async def search(self, query: str, *, limit: int, language: str) -> SearchResponse:
            captured.update(query=query, limit=limit, language=language)
            return SearchResponse(query=query, language=language, result_count=0, results=[])

    monkeypatch.setattr(
        "research_mcp_server.server._search_client",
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
        "research_mcp_server.server._search_client",
        FailingClient(),
    )

    with pytest.raises(ValueError, match="language code"):
        await search("Swift", language="../en")


@pytest.mark.asyncio
async def test_index_search_rejects_whitespace_question_before_io() -> None:
    with pytest.raises(ValueError, match="only whitespace"):
        await search_index("   ")
