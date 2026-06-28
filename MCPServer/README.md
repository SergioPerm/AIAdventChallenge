# AIAdvent MCP Orchestration Servers

Three independent FastMCP servers used by the AIAdventMac agent:

```text
OpenAI model
    ↓ selects a qualified tool
MultiMCPToolService
    ├── Research MCP  :8000
    ├── Documents MCP :8001
    └── Workspace MCP :8002
```

The model chooses tools and their order. Swift only discovers tools, qualifies their names, routes calls to the owning server, and returns results to the model. The Python servers do not call each other and do not contain a hard-coded workflow.

## Requirements

- Python 3.11+
- `uv`
- an OpenAI API key for model-driven orchestration in AIAdventMac

Wikipedia search is public and does not require an API key. The document tools are deterministic and do not make model calls.

## Install

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv sync --extra dev
```

Default settings:

```env
MCP_HOST=127.0.0.1
RESEARCH_MCP_PORT=8000
DOCUMENTS_MCP_PORT=8001
WORKSPACE_MCP_PORT=8002
WIKIPEDIA_HTTP_TIMEOUT_SECONDS=15
MCP_OUTPUT_DIR=./output
```

Generated files stay under `MCPServer/output/`, which is ignored by Git.

## Run all servers

Open three terminal sessions in `MCPServer/`.

Research MCP:

```bash
.venv/bin/uv run aiadvent-research-mcp
```

Documents MCP:

```bash
.venv/bin/uv run aiadvent-documents-mcp
```

Workspace MCP:

```bash
.venv/bin/uv run aiadvent-workspace-mcp
```

Endpoints:

| Server | Endpoint | Native tools |
|---|---|---|
| Research MCP | `http://127.0.0.1:8000/mcp` | `search` |
| Documents MCP | `http://127.0.0.1:8001/mcp` | `summarize`, `compare`, `render_report` |
| Workspace MCP | `http://127.0.0.1:8002/mcp` | `save_markdown`, `read_file`, `verify_file` |

## Tool routing

AIAdventMac exposes qualified names to the model:

```text
research__search
documents__summarize
documents__compare
documents__render_report
workspace__save_markdown
workspace__read_file
workspace__verify_file
```

For example, a model call to `documents__compare` is routed to native tool `compare` at `http://127.0.0.1:8001/mcp`.

The router uses a discovered route table rather than parsing the name during execution. This prevents calls to unknown or unregistered tools.

## Full usage example

1. Start all three MCP servers.
2. Run the `AIAdventMac` scheme.
3. Enter an OpenAI API key.
4. Keep `Use MCP orchestration` enabled.
5. Send:

```text
Найди в Wikipedia информацию о Structured Concurrency в Swift и Kotlin.
Сравни подходы, подготовь Markdown-отчёт, сохрани его как
structured-concurrency-comparison.md и проверь сохранённый файл.
```

Expected model-driven flow:

```text
research__search("Swift Structured Concurrency")
research__search("Kotlin Structured Concurrency")
documents__compare(<both complete search results>)
documents__render_report(<complete comparison result>)
workspace__save_markdown(<rendered markdown>)
workspace__verify_file(<actual filename returned by save_markdown>)
final model response
```

The exact filename returned by `save_markdown` must be used for verification because an existing file causes a numeric suffix such as `-2`.

The macOS sidebar shows the last MCP flow with sequence number, server, native tool, round, status, and duration. The same information is logged in this form:

```text
[MCP #1] round=1 server=research tool=search status=succeeded duration_ms=412
```

## Tool-selection checks

Research only:

```text
Найди в Wikipedia информацию об actor model.
```

Expected:

```text
research__search → final response
```

Research and processing without storage:

```text
Найди информацию о Swift actors и сделай краткую выжимку. Файл не создавай.
```

Expected:

```text
research__search → documents__summarize → final response
```

Storage only:

```text
Сохрани следующий Markdown как meeting-note.md: # Meeting

Release on Friday.
```

Expected:

```text
workspace__save_markdown → final response
```

## Tests

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run --extra dev pytest
```

The tests cover:

- exact independent tool sets;
- Wikipedia response parsing and errors;
- summaries, comparisons, and Markdown rendering;
- the complete cross-server data flow;
- safe paths and collision-safe filenames;
- reads, existence checks, byte counts, and SHA-256.

Run the deterministic Swift registry/router smoke test from the project root:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/App/MCPToolService.swift \
  MCPServer/tests/MCPToolRouterSmoke.swift \
  -o /tmp/aiadvent-mcp-router-smoke
/tmp/aiadvent-mcp-router-smoke
```

It verifies qualified naming, duplicate native tool names across servers, owner routing, unknown-tool rejection, duplicate server IDs, and disconnecting every client.

For protocol-level inspection:

```bash
npx -y @modelcontextprotocol/inspector
```

Connect with `Streamable HTTP` to each endpoint separately and verify its native tool set.

With all three servers running, execute the reproducible real-HTTP long flow:

```bash
.venv/bin/python scripts/smoke_multi_server.py
```

It performs six ordered tool calls across all three endpoints, verifies the saved report by SHA-256, prints the flow, and removes the smoke-test file.
