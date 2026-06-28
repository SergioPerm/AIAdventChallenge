from __future__ import annotations

import asyncio
import hashlib
import json
from pathlib import Path
from typing import Any, Awaitable, Callable, TypeVar

from mcp import ClientSession
from mcp.client.streamable_http import streamable_http_client

ENDPOINTS = {
    "research": "http://127.0.0.1:8000/mcp",
    "documents": "http://127.0.0.1:8001/mcp",
    "workspace": "http://127.0.0.1:8002/mcp",
}
T = TypeVar("T")


async def with_session(
    endpoint: str,
    operation: Callable[[ClientSession], Awaitable[T]],
) -> T:
    async with streamable_http_client(endpoint) as (read, write, _):
        async with ClientSession(read, write) as session:
            await session.initialize()
            return await operation(session)


async def list_tool_names(endpoint: str) -> list[str]:
    result = await with_session(endpoint, lambda session: session.list_tools())
    return [tool.name for tool in result.tools]


async def call_tool(endpoint: str, name: str, arguments: dict[str, Any]) -> dict[str, Any]:
    result = await with_session(
        endpoint,
        lambda session: session.call_tool(name, arguments=arguments),
    )
    if result.isError:
        raise RuntimeError(f"{name} failed: {result.content}")

    payload = result.structuredContent
    if isinstance(payload, dict) and set(payload) == {"result"}:
        payload = payload["result"]
    if isinstance(payload, dict):
        return payload

    text = "\n".join(item.text for item in result.content if hasattr(item, "text"))
    parsed = json.loads(text)
    if not isinstance(parsed, dict):
        raise TypeError(f"{name} returned a non-object result")
    return parsed


async def main() -> None:
    tool_sets = {
        server: await list_tool_names(endpoint)
        for server, endpoint in ENDPOINTS.items()
    }
    expected_tool_sets = {
        "research": ["search"],
        "documents": ["summarize", "compare", "render_report"],
        "workspace": ["save_markdown", "read_file", "verify_file"],
    }
    if tool_sets != expected_tool_sets:
        raise AssertionError(f"Unexpected MCP tool sets: {tool_sets}")

    swift = await call_tool(
        ENDPOINTS["research"],
        "search",
        {"query": "Swift structured concurrency", "limit": 2, "language": "en"},
    )
    kotlin = await call_tool(
        ENDPOINTS["research"],
        "search",
        {"query": "Kotlin structured concurrency", "limit": 2, "language": "en"},
    )
    comparison = await call_tool(
        ENDPOINTS["documents"],
        "compare",
        {
            "contents": [json.dumps(swift), json.dumps(kotlin)],
            "title": "Structured Concurrency Comparison",
        },
    )
    report = await call_tool(
        ENDPOINTS["documents"],
        "render_report",
        {"content": json.dumps(comparison)},
    )
    saved = await call_tool(
        ENDPOINTS["workspace"],
        "save_markdown",
        {
            "content": report["markdown"],
            "filename": "orchestration-smoke.md",
        },
    )

    saved_path = Path(saved["path"])
    try:
        verified = await call_tool(
            ENDPOINTS["workspace"],
            "verify_file",
            {"filename": saved["filename"]},
        )
        if verified["exists"] is not True:
            raise AssertionError("Workspace MCP did not find the saved report")
        if verified["sha256"] != saved["sha256"]:
            raise AssertionError("save_markdown and verify_file returned different hashes")
        if hashlib.sha256(saved_path.read_bytes()).hexdigest() != saved["sha256"]:
            raise AssertionError("On-disk report hash does not match the MCP result")
        if "Swift structured concurrency" not in report["markdown"]:
            raise AssertionError("Rendered report lost the Swift research result")
        if "Kotlin structured concurrency" not in report["markdown"]:
            raise AssertionError("Rendered report lost the Kotlin research result")

        print(
            json.dumps(
                {
                    "tools": tool_sets,
                    "flow": [
                        "research/search",
                        "research/search",
                        "documents/compare",
                        "documents/render_report",
                        "workspace/save_markdown",
                        "workspace/verify_file",
                    ],
                    "filename": saved["filename"],
                    "bytes": saved["bytes_written"],
                    "sha256": saved["sha256"],
                },
                indent=2,
            )
        )
    finally:
        saved_path.unlink(missing_ok=True)


if __name__ == "__main__":
    asyncio.run(main())
