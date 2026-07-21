# Local RAG connection

## Indexing MCP is unavailable

Day 28 — Ollama + RAG requires the Indexing MCP server at `http://127.0.0.1:8003/mcp`. Start the server from `MCPServer` with `uv run aiadvent-indexing-mcp`, then use **Check local RAG** in the application.

## Project files changed or moved

The document index is a snapshot of the selected corpus root. After moving the project folder or changing the documents, rebuild the index before asking a RAG question.
