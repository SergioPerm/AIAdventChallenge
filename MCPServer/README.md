# AIAdvent Research Notes MCP Server

Local FastMCP server with three independent tools that the AIAdvent agent can compose from a natural-language request:

```text
search → summarize → save_to_file
```

The order is not hard-coded in the client or server. The model may call one tool, a subset, or the full chain according to user intent.

## Requirements

- Python 3.11+
- `uv` (recommended) or a standard virtual environment

Wikipedia search is public and does not require an API key. The OpenAI key is used only by the AIAdvent macOS app to choose and orchestrate MCP tools.

## Configure

```bash
cd MCPServer
cp .env.example .env
```

Defaults:

```env
MCP_HOST=127.0.0.1
MCP_PORT=8000
WIKIPEDIA_HTTP_TIMEOUT_SECONDS=15
MCP_OUTPUT_DIR=./output
```

Generated notes are stored under `MCPServer/output/`, which is ignored by Git.

## Install and run

With the existing project environment:

```bash
cd MCPServer
.venv/bin/uv sync --extra dev
.venv/bin/uv run aiadvent-research-pipeline-mcp
```

With a globally installed `uv`:

```bash
cd MCPServer
uv sync --extra dev
uv run aiadvent-research-pipeline-mcp
```

Endpoint:

```text
http://127.0.0.1:8000/mcp
```

## MCP tools

### `search`

Searches Wikipedia and returns ordered plain-text extracts with source URLs.

```json
{
  "query": "Swift Concurrency",
  "limit": 5,
  "language": "en"
}
```

### `summarize`

Creates an extractive structured note from plain text or from the complete JSON returned by `search`. Source URLs are preserved.

```json
{
  "content": "<search JSON>",
  "max_points": 5,
  "title": "Swift Concurrency"
}
```

### `save_to_file`

Writes Markdown only inside the configured output directory. It rejects absolute paths and directory traversal, and does not overwrite an existing note.

```json
{
  "content": "# Swift Concurrency\n\n...",
  "filename": "swift-concurrency.md"
}
```

The result contains the absolute saved path, byte count, and SHA-256 digest.

## Test

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest
```

For protocol-level inspection:

```bash
npx -y @modelcontextprotocol/inspector
```

Select `Streamable HTTP`, connect to `http://127.0.0.1:8000/mcp`, and verify that `tools/list` contains exactly:

- `search`
- `summarize`
- `save_to_file`

Each tool can be called independently. To exercise the full chain manually, pass the complete result of `search` into `summarize.content`, then pass `summarize.markdown` into `save_to_file.content`.

## Use from AIAdventMac

1. Keep the MCP server running.
2. Run the `AIAdventMac` scheme.
3. Enter an OpenAI API key.
4. Keep `Use custom MCP server` enabled.
5. Send:

   ```text
   Найди в Wikipedia информацию о Swift Concurrency, сделай краткую выжимку и сохрани её в swift-concurrency.md.
   ```

The expected model-selected flow is `search → summarize → save_to_file → final answer`. For a request that does not ask to save, `save_to_file` should not be called.
