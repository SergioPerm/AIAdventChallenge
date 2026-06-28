import pytest

from tech_radar_mcp_server.server import application, application_lifespan, mcp


@pytest.mark.asyncio
async def test_server_registers_only_tech_radar_tools_with_schema() -> None:
    tools = await mcp.list_tools()
    tools_by_name = {tool.name: tool for tool in tools}

    assert "get_repository_summary" not in tools_by_name
    assert {
        "configure_tech_radar",
        "get_tech_digest",
        "get_tech_radar_status",
        "run_tech_collection_now",
    } <= set(tools_by_name)

    configure_schema = tools_by_name["configure_tech_radar"].inputSchema
    assert configure_schema["required"] == ["topics"]
    assert configure_schema["properties"]["topics"]["type"] == "array"
    assert configure_schema["properties"]["collection_interval_minutes"]["anyOf"][0]["minimum"] == 5

    digest_schema = tools_by_name["get_tech_digest"].inputSchema
    assert digest_schema["properties"]["limit"]["maximum"] == 30


def test_scheduler_lifecycle_is_bound_to_the_outer_asgi_application() -> None:
    assert application.router.lifespan_context is application_lifespan
