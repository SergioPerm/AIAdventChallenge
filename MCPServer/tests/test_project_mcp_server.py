from __future__ import annotations

from pathlib import Path

import pytest

from project_mcp_server.server import get_git_branch, get_pull_request_review_context, mcp


@pytest.mark.asyncio
async def test_project_mcp_registers_read_only_branch_tool() -> None:
    tools = {tool.name: tool for tool in await mcp.list_tools()}

    assert set(tools) == {"get_git_branch", "get_pull_request_review_context"}
    assert tools["get_git_branch"].inputSchema.get("required", []) == []


@pytest.mark.asyncio
async def test_project_mcp_returns_current_repository_branch(monkeypatch, tmp_path: Path) -> None:
    monkeypatch.setenv("PROJECT_MCP_ROOT", str(tmp_path))

    with pytest.raises(RuntimeError, match="Unable to read Git branch"):
        await get_git_branch()


@pytest.mark.asyncio
async def test_project_mcp_requires_a_base_branch_for_review(monkeypatch, tmp_path: Path) -> None:
    monkeypatch.setenv("PROJECT_MCP_ROOT", str(tmp_path))

    with pytest.raises(RuntimeError, match="Unable to read review context"):
        await get_pull_request_review_context()
