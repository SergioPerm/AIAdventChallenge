from __future__ import annotations

from pathlib import Path

import pytest

from project_files_mcp_server.file_store import ProjectFileStore, UnsafeProjectPathError


def _project(root: Path) -> ProjectFileStore:
    (root / "AIAdvent" / "App").mkdir(parents=True)
    (root / "MCPServer").mkdir()
    (root / "AIAdvent" / "App" / "MCPToolService.swift").write_text(
        "// MCP endpoint\nlet endpoint = URL(string: \"http://127.0.0.1:8000/mcp\")\n",
        encoding="utf-8",
    )
    (root / "AIAdvent" / "App" / "App.swift").write_text(
        "let service = MultiMCPToolService()\n",
        encoding="utf-8",
    )
    (root / "MCPServer" / "README.md").write_text(
        "# MCP\n\nResearch MCP runs on port 8000.\n",
        encoding="utf-8",
    )
    (root / ".env").write_text("API_KEY=secret", encoding="utf-8")
    return ProjectFileStore(root)


def test_lists_and_searches_across_multiple_approved_files(tmp_path: Path) -> None:
    store = _project(tmp_path)

    listed = store.list_files(None, limit=20)
    found = store.search_text("MCP", None, limit=20)

    assert "AIAdvent/App/MCPToolService.swift" in listed.files
    assert ".env" not in listed.files
    assert found.searched_files == 3
    assert {match.path for match in found.matches} == {
        "AIAdvent/App/MCPToolService.swift",
        "AIAdvent/App/App.swift",
        "MCPServer/README.md",
    }


def test_blocks_secrets_and_paths_outside_project(tmp_path: Path) -> None:
    store = _project(tmp_path)

    with pytest.raises(UnsafeProjectPathError):
        store.read_file(".env")
    with pytest.raises(UnsafeProjectPathError):
        store.read_file("../outside.md")
    with pytest.raises(UnsafeProjectPathError):
        store.list_files(".git", limit=10)


def test_writes_reproducible_generated_markdown_and_returns_diff(tmp_path: Path) -> None:
    store = _project(tmp_path)
    path = "docs/generated/mcp-audit.md"

    created = store.write_generated_markdown(path, "# MCP audit\n\nAll endpoints are documented.\n")
    updated = store.write_generated_markdown(path, "# MCP audit\n\nOne endpoint is missing from docs.\n")

    assert created.created is True
    assert "+# MCP audit" in created.diff
    assert updated.created is False
    assert "-All endpoints are documented." in updated.diff
    assert "+One endpoint is missing from docs." in updated.diff
    assert (tmp_path / path).read_text(encoding="utf-8") == "# MCP audit\n\nOne endpoint is missing from docs.\n"


@pytest.mark.parametrize("path", ["README.md", "docs/audit.md", "docs/generated/audit.txt", "../docs/generated/audit.md"])
def test_rejects_writes_outside_generated_markdown_scope(tmp_path: Path, path: str) -> None:
    store = _project(tmp_path)

    with pytest.raises(UnsafeProjectPathError):
        store.write_generated_markdown(path, "# No")
