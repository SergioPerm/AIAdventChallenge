# AIAdvent MCP Orchestration and Document Indexing

Eight independent FastMCP servers used by AIAdventMac:

```text
OpenAI model
    ↓ selects a qualified tool
MultiMCPToolService
    ├── Research MCP  :8000
    ├── Documents MCP :8001
    ├── Workspace MCP :8002
    └── Indexing MCP  :8003
    └── Project MCP   :8004
    └── Support CRM MCP :8005
    └── Project File MCP :8006
    └── Release Prep MCP :8007
```

The model chooses tools and their order. Swift only discovers tools, qualifies their names, routes calls to the owning server, and returns results to the model. The Python servers do not call each other and do not contain a hard-coded workflow.

## Requirements

- Python 3.11+
- `uv`
- Ollama with `embeddinggemma` for real document-index builds
- an OpenAI API key for model-driven orchestration in AIAdventMac

Wikipedia search is public and does not require an API key. The document tools are deterministic and do not make model calls.

Install and start the local embedding runtime:

```bash
brew install ollama
brew services start ollama
ollama pull embeddinggemma
```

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
INDEXING_MCP_PORT=8003
PROJECT_MCP_PORT=8004
PROJECT_MCP_ROOT=/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
OLLAMA_BASE_URL=http://127.0.0.1:11434
WIKIPEDIA_HTTP_TIMEOUT_SECONDS=15
MCP_OUTPUT_DIR=./output
MCP_INDEX_OUTPUT_DIR=./output/document-index
```

Generated files stay under `MCPServer/output/`, which is ignored by Git.

## Run all servers

Open four terminal sessions in `MCPServer/`.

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

Indexing MCP:

```bash
.venv/bin/uv run aiadvent-indexing-mcp
```

Project MCP (Day 31):

```bash
.venv/bin/uv run aiadvent-project-mcp
```

Support CRM MCP (Day 33):

```bash
.venv/bin/uv run aiadvent-support-mcp
```

Project File MCP (Day 34):

```bash
.venv/bin/uv run aiadvent-project-files-mcp
```

Release Prep MCP (Day 35):

```bash
.venv/bin/uv run aiadvent-release-prep-mcp
```

Endpoints:

| Server | Endpoint | Native tools |
|---|---|---|
| Research MCP | `http://127.0.0.1:8000/mcp` | `search` |
| Documents MCP | `http://127.0.0.1:8001/mcp` | `summarize`, `compare`, `render_report` |
| Workspace MCP | `http://127.0.0.1:8002/mcp` | `save_markdown`, `read_file`, `verify_file` |
| Indexing MCP | `http://127.0.0.1:8003/mcp` | `build_index`, `get_index_summary`, `inspect_chunks`, `list_index_sources`, `search_index` |
| Project MCP | `http://127.0.0.1:8004/mcp` | `get_git_branch` |
| Support CRM MCP | `http://127.0.0.1:8005/mcp` | `get_ticket_context`, `list_user_tickets` |
| Project File MCP | `http://127.0.0.1:8006/mcp` | `list_project_files`, `search_project_text`, `read_project_file`, `write_generated_markdown` |
| Release Prep MCP | `http://127.0.0.1:8007/mcp` | `collect_release_context`, `run_release_checks`, `write_release_report` |

## Day 21 document indexing

The indexing pipeline reads Markdown, plain text, Swift, Python, TOML and text-based PDF files. Generated folders such as `.git`, `.build`, `.pytest_cache`, `DerivedData`, `.venv`, `__pycache__` and `output` are skipped.

Every run applies both strategies to the same corpus snapshot:

- `fixed`: 220-word windows with 40-word overlap by default;
- `structural`: Markdown headings, Swift/Python declarations, TOML sections and PDF pages, with oversized sections capped at 320 words.

Every chunk includes `source`, `file_name`, `title`, `section`, stable `chunk_id`, strategy, offsets, size and document type. Ollama generates batch embeddings through `POST /api/embed`; normalized vectors are stored as little-endian Float32 BLOBs in SQLite.

Build from the macOS `Document Index` sheet or from the command line:

```bash
.venv/bin/uv run aiadvent-build-index \
  /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
```

For a fast deterministic smoke build that does not require Ollama:

```bash
MCP_INDEX_OUTPUT_DIR=/tmp/aiadvent-index-smoke \
  .venv/bin/uv run aiadvent-build-index .. --fake-embedder
```

Production artifacts are written to `output/document-index/`:

```text
aiadvent-index.sqlite3
chunking-comparison.md
index-manifest.json
chunks-preview.jsonl
```

The report compares chunk-size distributions, overlap volume, section counts, Recall@3, MRR and top-1 source accuracy over the tracked AIAdvent evaluation questions. The fake embedder exists only for automated tests; the accepted Day 21 result must use Ollama.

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
indexing__build_index
indexing__get_index_summary
indexing__inspect_chunks
indexing__list_index_sources
indexing__search_index
```

## Day 22: semantic retrieval

`search_index` выполняет обязательный retrieval-шаг RAG над последним completed SQLite-индексом:

```text
question → Ollama query embedding → cosine similarity → ranked chunks
```

Аргументы:

- `question` — непустой вопрос;
- `strategy` — `fixed` или `structural`, default `fixed`;
- `top_k` — от 1 до 12, default 4.

Модель и dimension берутся из metadata активного index run. Query embedding создаётся той же моделью, после чего stored little-endian Float32 vectors декодируются и ранжируются по dot product нормализованных векторов. Финальная выборка предпочитает разные source-файлы и добавляет второй chunk одного source только при нехватке уникальных sources.

Ответ содержит `rank`, `score`, `source`, `section`, `chunk_id`, offsets и полный текст каждого найденного чанка.

Пример MCP call:

```json
{
  "question": "Где регистрируются MCP endpoints?",
  "strategy": "fixed",
  "top_k": 4
}
```

Контрольный набор Day 22 находится в:

```text
evaluation/rag-control-questions.json
```

## Day 23: filtering and heuristic reranking

`search_index` сохраняет Basic RAG compatibility и принимает расширенную конфигурацию:

```json
{
  "question": "rewritten semantic search query",
  "original_question": "original user question",
  "retrieval_mode": "enhanced",
  "strategy": "fixed",
  "candidate_k": 12,
  "top_k": 4,
  "similarity_threshold": 0.4
}
```

Enhanced flow:

```text
raw cosine candidates
→ similarity threshold
→ 0.85 cosine + 0.10 lexical + 0.05 metadata
→ source diversity
→ final top-K
```

`retrieval.py` содержит детерминированные tokenization, filtering, score calculation и source-diverse selection. Query rewrite выполняется macOS-клиентом через OpenAI до MCP call; Indexing MCP не получает API key и по-прежнему использует Ollama только для embeddings.

Response дополнительно возвращает:

- `original_query`, `retrieval_query`, `retrieval_mode`;
- `candidate_count`, `post_threshold_count`, `filtered_count`;
- final `hits` и `filtered_out`;
- `candidate_rank`, `similarity_score`, `lexical_score`, `metadata_score`, final `score`;
- `passed_threshold` и `filter_reason`.

Если ни один chunk не прошёл threshold, response остаётся успешным с пустым `hits`. Это позволяет grounded agent честно сообщить об отсутствии подходящего контекста без скрытого fallback.

For example, a model call to `documents__compare` is routed to native tool `compare` at `http://127.0.0.1:8001/mcp`.

The router uses a discovered route table rather than parsing the name during execution. This prevents calls to unknown or unregistered tools.

## Full usage example

1. Start all four MCP servers.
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
- document loading for supported types and generated-directory exclusions;
- fixed overlap and structure-aware Markdown/Swift/Python chunking;
- stable chunk IDs and required metadata;
- SQLite Float32 embedding round-trip and failed-run isolation;
- complete dual-strategy pipeline, evaluation metrics and artifacts;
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

Verify that the Swift macOS models decode the generated Python manifest:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/Mac/DocumentIndexModels.swift \
  MCPServer/tests/DocumentIndexDecodeSmoke.swift \
  -o /tmp/aiadvent-index-decode-smoke
/tmp/aiadvent-index-decode-smoke \
  MCPServer/output/document-index/index-manifest.json
```

Verify persistence of every macOS Document Index setting:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/Mac/DocumentIndexSettingsStore.swift \
  MCPServer/tests/DocumentIndexSettingsSmoke.swift \
  -o /tmp/aiadvent-index-settings-smoke
/tmp/aiadvent-index-settings-smoke
```

For protocol-level inspection:

```bash
npx -y @modelcontextprotocol/inspector
```

Connect with `Streamable HTTP` to each endpoint separately and verify its native tool set.

With all four servers running and a completed document index, execute the reproducible real-HTTP flow:

```bash
.venv/bin/python scripts/smoke_multi_server.py
```

It verifies all four tool catalogs, performs the research/report/storage flow, checks both Basic and Enhanced retrieval including reranker trace fields, reads the latest index summary and structural chunk previews, verifies the saved report by SHA-256, and removes the smoke-test file.
