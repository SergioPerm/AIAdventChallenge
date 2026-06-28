import pytest

from github_mcp_server.server import _validated_github_name, mcp


@pytest.mark.asyncio
async def test_server_registers_repository_summary_tool_with_schema() -> None:
    tools = await mcp.list_tools()
    tool = next(tool for tool in tools if tool.name == "get_repository_summary")

    assert "GitHub repository" in tool.description
    assert set(tool.inputSchema["required"]) == {"owner", "repository"}
    assert tool.inputSchema["properties"]["owner"]["type"] == "string"
    assert tool.inputSchema["properties"]["repository"]["type"] == "string"


def test_github_names_are_normalized_and_validated() -> None:
    assert _validated_github_name(" swiftlang ", "owner") == "swiftlang"

    with pytest.raises(ValueError, match="unsupported characters"):
        _validated_github_name("swift/lang", "owner")

