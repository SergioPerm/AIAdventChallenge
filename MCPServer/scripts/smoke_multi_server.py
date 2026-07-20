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
    "indexing": "http://127.0.0.1:8003/mcp",
    "project": "http://127.0.0.1:8004/mcp",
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
        "indexing": [
            "build_index",
            "get_index_summary",
            "inspect_chunks",
            "list_index_sources",
            "search_index",
        ],
        "project": ["get_git_branch"],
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

        index_summary = await call_tool(
            ENDPOINTS["indexing"],
            "get_index_summary",
            {},
        )
        if index_summary["available"] is not True:
            raise AssertionError("Indexing MCP did not expose the completed local index")
        chunk_preview = await call_tool(
            ENDPOINTS["indexing"],
            "inspect_chunks",
            {"strategy": "structural", "limit": 2},
        )
        if not chunk_preview["chunks"]:
            raise AssertionError("Indexing MCP returned no structural chunk previews")
        source_list = await call_tool(
            ENDPOINTS["indexing"],
            "list_index_sources",
            {"limit": 20},
        )
        if not source_list["sources"]:
            raise AssertionError("Indexing MCP returned no comparable sources")
        retrieval = await call_tool(
            ENDPOINTS["indexing"],
            "search_index",
            {
                "question": "Where are MCP server endpoints registered?",
                "strategy": "fixed",
                "top_k": 4,
            },
        )
        if not retrieval["hits"]:
            raise AssertionError("Indexing MCP returned no RAG retrieval hits")
        if retrieval["top_k"] != 4:
            raise AssertionError("Indexing MCP did not preserve the requested top-k")
        enhanced_retrieval = await call_tool(
            ENDPOINTS["indexing"],
            "search_index",
            {
                "question": "MCP server endpoint registration in AIAdventMacContainer",
                "original_question": "Where are MCP server endpoints registered?",
                "retrieval_mode": "enhanced",
                "strategy": "fixed",
                "candidate_k": 12,
                "top_k": 4,
                "similarity_threshold": 0.4,
            },
        )
        if enhanced_retrieval["retrieval_mode"] != "enhanced":
            raise AssertionError("Indexing MCP did not execute enhanced retrieval")
        if enhanced_retrieval["candidate_count"] <= len(enhanced_retrieval["hits"]):
            raise AssertionError("Enhanced retrieval did not retrieve a wider candidate set")
        if enhanced_retrieval["filtered_count"] != len(enhanced_retrieval["filtered_out"]):
            raise AssertionError("Enhanced retrieval returned inconsistent filter counts")
        if any("similarity_score" not in hit or "lexical_score" not in hit for hit in enhanced_retrieval["hits"]):
            raise AssertionError("Enhanced retrieval omitted score trace fields")
        git_branch = await call_tool(
            ENDPOINTS["project"],
            "get_git_branch",
            {},
        )
        if not git_branch.get("branch"):
            raise AssertionError("Project MCP returned an empty Git branch")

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
                        "indexing/get_index_summary",
                        "indexing/inspect_chunks",
                        "indexing/list_index_sources",
                        "indexing/search_index",
                        "indexing/search_index (enhanced)",
                        "project/get_git_branch",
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
