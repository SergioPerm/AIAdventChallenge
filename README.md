# AI Advent — Day 21: индексация документов

Локальный pipeline индексации документов для macOS-приложения AIAdvent.

Проект загружает документы и исходный код, разбивает их на чанки двумя способами, создаёт семантические embeddings через локальный Ollama и сохраняет индекс вместе с метаданными в SQLite.

## Задача

Требования Day 21:

- взять корпус объёмом не менее 20–30 страниц текста или эквивалентный объём кода;
- реализовать загрузку и извлечение текста из документов;
- добавить две стратегии chunking:
  - фиксированный размер;
  - разбиение по структуре документа;
- сгенерировать embeddings;
- сохранить локальный индекс;
- добавить к каждому чанку `source`, `title/file`, `section` и `chunk_id`;
- сравнить результаты двух стратегий.

## Что реализовано

### Corpus

Основной демонстрационный корпус — сам репозиторий AIAdvent.

Поддерживаемые форматы:

- Markdown — `.md`;
- plain text — `.txt`;
- Swift — `.swift`;
- Python — `.py`;
- TOML — `.toml`;
- PDF с текстовым слоем — `.pdf`.

Служебные и generated-каталоги `.git`, `.build`, `.pytest_cache`, `.venv`, `DerivedData`, `__pycache__`, `output` и другие исключаются из индексации.

### Fixed-size chunking

Baseline-стратегия:

- размер — 220 слов;
- overlap — 40 слов;
- последний короткий chunk сохраняется;
- chunk никогда не пересекает границу файла;
- section определяется по ближайшему предшествующему заголовку или declaration.

### Structure-aware chunking

Стратегия учитывает тип документа:

- Markdown разбивается по `H1…H6`;
- Swift — по types, extensions и functions;
- Python — по classes и functions;
- TOML — по sections;
- PDF — по страницам;
- TXT — по абзацам.

Секции больше 320 слов дополнительно делятся с overlap 30 слов.

### Embeddings

Production-индекс использует полностью локальную модель:

```text
Ollama + embeddinggemma
```

Запросы отправляются batch-ами в локальный `POST /api/embed`. Векторы нормализуются и сохраняются как little-endian Float32 BLOB.

В automated tests используется отдельный deterministic fake embedder, поэтому тесты не зависят от сети или запущенного Ollama.

### Метаданные

Каждый chunk содержит:

```text
chunk_id
document_id
source
file_name
title
section
strategy
document_type
chunk_index
start_offset / end_offset
page_number
word_count / char_count
content_sha256
```

`chunk_id` детерминирован и остаётся стабильным при повторной индексации неизменённого corpus с теми же параметрами.

### SQLite

Обе стратегии хранятся в одной локальной базе:

```text
MCPServer/output/document-index/aiadvent-index.sqlite3
```

Основные таблицы:

- `index_runs`;
- `documents`;
- `chunks`;
- `embeddings`.

Pipeline проверяет количество записей, одинаковую размерность embeddings, отсутствие chunks без vector и корректный Float32 round-trip после повторного открытия базы.

Generated-артефакты находятся в `MCPServer/output/` и не добавляются в Git.

## Архитектура

```mermaid
flowchart LR
    UI["AIAdventMac: Document Index"] --> Client["DocumentIndexClient"]
    Client --> MCP["Indexing MCP :8003"]
    MCP --> Loader["Document loaders"]
    Loader --> Fixed["Fixed-size chunker"]
    Loader --> Structural["Structure-aware chunker"]
    Fixed --> Ollama["Ollama embeddings"]
    Structural --> Ollama
    Ollama --> SQLite["SQLite index"]
    SQLite --> Evaluation["Recall@3 / MRR / Top-1"]
    Evaluation --> Report["Comparison report"]
```

Indexing реализован отдельным четвёртым MCP-сервисом и продолжает существующую multi-MCP архитектуру проекта:

| MCP server | Port | Tools |
|---|---:|---|
| Research | 8000 | `search` |
| Documents | 8001 | `summarize`, `compare`, `render_report` |
| Workspace | 8002 | `save_markdown`, `read_file`, `verify_file` |
| Indexing | 8003 | `build_index`, `get_index_summary`, `inspect_chunks`, `list_index_sources` |

## macOS-интерфейс

В `AIAdventMac` добавлен экран `Document Index`.

Он открывается как отдельное resizable macOS-окно, которое можно свободно растягивать по ширине и высоте для side-by-side сравнения.

В нём можно:

- выбрать corpus folder;
- указать Ollama model;
- настроить размеры и overlap обеих стратегий;
- автоматически восстановить выбранную папку, модель и параметры после закрытия окна или перезапуска приложения;
- построить оба индекса;
- увидеть количество документов, слов и страниц;
- сравнить количество и средний размер чанков;
- увидеть Recall@3 и MRR;
- выбрать один source-файл и сравнить его fixed/structural чанки в двух колонках;
- увидеть для каждого чанка размер, section, offsets и `chunk_id`;
- открыть generated-артефакты в Finder.

## Результат контрольного запуска

Индекс построен по текущему репозиторию с реальной моделью `embeddinggemma`:

| Метрика | Результат |
|---|---:|
| Документов | 132 |
| Слов | 43 066 |
| Оценка страниц | 172,3 |
| Embedding dimension | 768 |
| Fixed chunks | 291 |
| Structural chunks | 1 105 |
| Chunks без embedding | 0 |
| Полное время build | 28,6 с |

Сравнение retrieval-метрик:

| Метрика | Fixed | Structural |
|---|---:|---:|
| Recall@3 | 0,5000 | 0,1250 |
| MRR | 0,3344 | 0,2588 |
| Top-1 accuracy | 0,1250 | 0,1250 |

Результат показывает важный практический момент: structure-aware chunking сохраняет больше естественных секций, но сам по себе не гарантирует более высокое качество retrieval. На текущем небольшом evaluation-наборе fixed-size baseline оказался сильнее.

## Установка

### Python

```bash
cd MCPServer
.venv/bin/uv sync --extra dev
```

### Ollama

```bash
brew install ollama
brew services start ollama
ollama pull embeddinggemma
```

## Запуск

Запустить Indexing MCP:

```bash
cd MCPServer
.venv/bin/uv run aiadvent-indexing-mcp
```

После этого запустить схему `AIAdventMac` в Xcode и открыть `Document Index` в toolbar или sidebar.

Индекс также можно построить без UI:

```bash
cd MCPServer
.venv/bin/uv run aiadvent-build-index ..
```

## Generated-артефакты

После успешного build создаются:

```text
MCPServer/output/document-index/
├── aiadvent-index.sqlite3
├── chunking-comparison.md
├── index-manifest.json
└── chunks-preview.jsonl
```

## Проверка

Python tests:

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest
```

Результат:

```text
32 passed
```

Проверены:

- loaders и excludes;
- fixed overlap;
- structural chunking Markdown/Swift/Python;
- стабильные IDs и метаданные;
- SQLite schema и Float32 round-trip;
- отсутствие chunks без embeddings;
- изоляция failed runs;
- comparison report и retrieval evaluation;
- каталог MCP tools;
- настоящий HTTP flow через четыре MCP-сервера;
- декодирование Python-результата Swift-моделями;
- сохранение и восстановление всех настроек Document Index;
- сборка `AIAdventMac`.

## Документация

- [Подробный план](DOCUMENT_INDEXING_PLAN.md)
- [Test cases](DOCUMENT_INDEXING_TEST_CASES.md)
- [Пошаговый сценарий скринкаста](DOCUMENT_INDEXING_SCREENCAST.md)
- [Команды MCP и smoke tests](MCPServer/README.md)
