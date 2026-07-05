# Handoff context for the next agent

Актуально на 5 июля 2026 года, timezone Asia/Nicosia.

## Репозиторий и Git

```text
Workspace: /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
Current branch: task/day22
HEAD: a28a41c Day 21 done
Day 21 branch: task/day21
Remote Day 21: origin/task/day21
```

До создания этого handoff-файла worktree был clean. Все изменения Day 21 уже находятся в commit `a28a41c`.

Не откатывать и не переписывать реализованный Day 21 без явного запроса пользователя.

## Что запросил пользователь

Day 21: локальная индексация документов в контексте существующего macOS-проекта AIAdvent.

Обязательный результат:

- corpus не меньше 20–30 страниц;
- fixed-size chunking;
- structure-aware chunking;
- реальные embeddings;
- локальный индекс;
- metadata `source`, `title/file`, `section`, `chunk_id`;
- сравнение двух стратегий.

Пользователь выбрал рекомендованный вариант:

- локальный Ollama;
- модель `embeddinggemma`;
- corpus — сам AIAdventProject;
- полноценный macOS UI;
- отдельный Indexing MCP.

## Что реализовано

### Python indexing pipeline

Package:

```text
MCPServer/src/indexing_mcp_server/
├── __init__.py
├── server.py
├── cli.py
├── models.py
├── loaders.py
├── chunkers.py
├── embedders.py
├── storage.py
├── evaluator.py
├── report.py
└── pipeline.py
```

Pipeline:

```text
scan → load/extract → fixed + structural chunks
→ Ollama batch embeddings → SQLite → evaluation → artifacts
```

Поддерживаемые типы:

- `.md`;
- `.txt`;
- `.swift`;
- `.py`;
- `.toml`;
- text-based `.pdf` через `pypdf`.

Исключаются `.git`, `.build`, `.idea`, `.pytest_cache`, `.swiftpm`, `.venv`, `DerivedData`, `build`, `__pycache__`, `Pods`, `xcuserdata`, `output`, `outputs`.

### Chunking

Fixed defaults:

```text
size = 220 words
overlap = 40 words
```

Structural defaults:

```text
max section = 320 words
oversized-section overlap = 30 words
```

Structural boundaries:

- Markdown headings `H1…H6`;
- Swift declarations;
- Python class/def/async def;
- TOML sections;
- PDF pages;
- TXT paragraphs;
- fallback на безопасное разбиение.

Offsets — полуинтервалы `[start, end)`. Небольшие gaps между structural chunks состоят из whitespace/newlines, которые удаляются по краям chunk text. Обычные structural sections не имеют overlap; overlap появляется только при sub-split oversized section.

### Embeddings

Production provider:

```text
Ollama POST /api/embed
model: embeddinggemma
dimension: 768
batch input
L2-normalized vectors
```

Tests используют `DeterministicEmbeddingProvider`; он не используется для production index.

### SQLite

Generated database:

```text
MCPServer/output/document-index/aiadvent-index.sqlite3
```

Tables:

- `index_runs`;
- `documents`;
- `chunks`;
- `embeddings`.

Embeddings хранятся как little-endian Float32 BLOB. Для 768 dimensions один BLOB занимает 3072 bytes.

Run имеет статус `building`, `completed`, `failed` или `cancelled`. Latest index выбирается только среди completed runs.

### Generated artifacts

Каталог исключён из Git:

```text
MCPServer/output/document-index/
├── aiadvent-index.sqlite3
├── chunking-comparison.md
├── index-manifest.json
└── chunks-preview.jsonl
```

### Indexing MCP

Endpoint:

```text
http://127.0.0.1:8003/mcp
```

Tools:

- `build_index`;
- `get_index_summary`;
- `inspect_chunks` — поддерживает exact `source` filter;
- `list_index_sources` — возвращает source и counts обеих стратегий для UI comparison.

В model-facing multi-MCP catalog имена становятся `indexing__...`.

### macOS UI

Файлы:

```text
AIAdvent/Mac/DocumentIndexModels.swift
AIAdvent/Mac/DocumentIndexSettingsStore.swift
AIAdvent/Mac/DocumentIndexClient.swift
AIAdvent/Mac/DocumentIndexView.swift
```

Document Index:

- открывается отдельным resizable macOS window, не sheet;
- window ID: `document-index`;
- default size: 1100×820;
- minimum content size: 760×620;
- открывается из toolbar и sidebar через `openWindow`;
- folder, Ollama model и все четыре chunking settings сохраняются автоматически;
- folder сохраняется как path + macOS bookmark;
- есть `Reset defaults`;
- показывает corpus size, model, dimensions, duration;
- показывает общие Fixed/Structural metrics;
- имеет понятный side-by-side comparison одного выбранного source;
- слева все fixed chunks, справа structural chunks того же файла;
- card показывает word/char count, section, range `[start, end)`, chunk ID и text;
- source picker показывает counts `N fixed / M structural`;
- `Show artifacts in Finder` открывает SQLite location.

Для наглядной демонстрации выбирать:

```text
AIAdvent/App/AIAdventModel.swift
```

В последнем index для него:

```text
1 fixed chunk
4 structural chunks
```

Structural chunks соответствуют module header, enum, extension и Pricing struct.

## Последний реальный index

Latest completed run:

```text
run_id: 9311b32c300b4953bbbbfe57e86e07d6
status: completed
model: embeddinggemma
dimension: 768
documents: 136
words: 44 791
estimated pages: 179.2
fixed chunks: 303
fixed average: 169.9 words
structural chunks: 1 151
structural average: 39.0 words
duration: ~29.7 seconds
```

Latest retrieval metrics:

```text
fixed Recall@3: 0.500
fixed MRR: 0.3341
structural Recall@3: 0.125
structural MRR: 0.2556
```

Не утверждать, что fixed всегда лучше. Это результат конкретного corpus, `embeddinggemma` и текущего evaluation-набора.

## Evaluation questions

Tracked dataset:

```text
MCPServer/evaluation/aiadvent-questions.json
```

Метрики:

- Recall@3;
- MRR;
- top-1 expected-source accuracy.

## Тесты и проверки

Последнее подтверждённое состояние:

```text
Python: 32 passed
AIAdventMac: BUILD SUCCEEDED
git diff --check: clean
MCP router smoke: passed
Swift result decode smoke: passed
Swift settings persistence smoke: passed
real four-server HTTP smoke: passed
SQLite missing embeddings: 0
forbidden .pytest_cache sources: 0
```

Tests:

```text
MCPServer/tests/test_indexing_loaders.py
MCPServer/tests/test_indexing_chunkers.py
MCPServer/tests/test_indexing_pipeline.py
MCPServer/tests/test_servers.py
MCPServer/tests/DocumentIndexDecodeSmoke.swift
MCPServer/tests/DocumentIndexSettingsSmoke.swift
```

Python test command:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run --extra dev pytest -q
```

macOS build:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild -quiet \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

HTTP smoke:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Smoke проверяет каталоги и реальные calls всех четырёх MCP.

## Текущее состояние процессов

На момент handoff запущены:

```text
Research MCP  :8000 PID 95419
Documents MCP :8001 PID 95418
Workspace MCP :8002 PID 95429
Indexing MCP  :8003 PID 2494
AIAdventMac PID 12349
Ollama: Homebrew service started
embeddinggemma:latest installed, 621 MB
```

Проверить актуальное состояние, потому что PID могут измениться:

```bash
lsof -nP -iTCP:8000-8003 -sTCP:LISTEN
brew services list | rg ollama
ollama list
pgrep -fl AIAdventMac
```

Если процессы остановлены, команды запуска описаны ниже.

## Запуск

Ollama:

```bash
brew services start ollama
ollama pull embeddinggemma
```

Во всех четырёх вкладках сначала:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

Затем по одной команде:

```bash
.venv/bin/uv run aiadvent-research-mcp
.venv/bin/uv run aiadvent-documents-mcp
.venv/bin/uv run aiadvent-workspace-mcp
.venv/bin/uv run aiadvent-indexing-mcp
```

Важно: пользователь ранее запускал `.venv/bin/uv` из `~` и получал `no such file or directory`. Всегда сначала перейти в `MCPServer` либо использовать абсолютный путь.

Запуск приложения:

```bash
open /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent.xcodeproj
```

Scheme: `AIAdventMac`.

После изменений UI обязательно остановить старый Run и запустить приложение заново; `open` уже работающего app не загружает новый binary.

## Документация для пользователя

```text
README.md
DOCUMENT_INDEXING_PLAN.md
DOCUMENT_INDEXING_TEST_CASES.md
DOCUMENT_INDEXING_SCREENCAST.md
MCPServer/README.md
```

Особенно важен:

```text
DOCUMENT_INDEXING_SCREENCAST.md
```

Это подробный сценарий на 6–8 минут:

- что нажимать;
- что говорить;
- какие values показать;
- SQL для corpus/chunks/metadata/embeddings;
- доказательство `chunks_without_embedding = 0`;
- короткая версия на 3 минуты;
- mapping требований задания на доказательства.

## Последние пожелания пользователя

Пользователь справедливо критиковал неясный старый flat `Chunk preview`. Он ожидает практичный и очевидный UX, а не сырые списки.

Последние исправления:

- side-by-side одного и того же файла;
- source picker;
- counts обеих стратегий;
- metadata в каждой card;
- offsets в формате `[start, end)`;
- отдельное resizable window;
- persistence всех settings;
- подробная инструкция для скринкаста.

Если UI снова меняется, описание test cases и screencast guide нужно обновлять одновременно.

## Что не входит в Day 21

Пока не реализованы как пользовательская функция:

- semantic query UI;
- автоматическая подстановка retrieved chunks в prompt;
- полноценный RAG answer generation;
- reranking;
- hybrid BM25/vector search;
- citations в ответе;
- incremental file watcher;
- OCR scanned PDF.

SQLite schema, metadata и embeddings уже готовы для следующего этапа retrieval (вероятно Day 22), но не начинать Day 22 без конкретного запроса пользователя.

## Неочевидные детали

- `MCPServer/output/` ignored by Git, поэтому generated index существует локально, но не попадает в commit.
- `Load Latest` не перестраивает index: он читает последний completed run.
- `Build both indexes` реально вызывает Ollama и занимает около 30 секунд на текущем corpus.
- `MultiMCPToolService.availableTools()` требует доступности всех зарегистрированных серверов, если MCP orchestration включена.
- Folder bookmark хранится для macOS UI, но сам Python MCP читает corpus как локальный процесс по переданному path.
- Structural strategy создаёт значительно больше маленьких chunks; это ожидаемая характеристика текущего declaration-aware parser, а не потеря документов.
- Generated report может показывать меньшую retrieval quality structural strategy; это честный результат, а не тестовый failure.

