# План Day 21: локальная индексация документов

## Статус

Черновик архитектуры для согласования перед реализацией.

План подготовлен по текущему состоянию `AIAdventMac`, существующей multi-MCP архитектуре и примерам коллег. Вопросы, от которых зависит реализация, собраны в конце документа.

## Цель

Добавить в AIAdventMac полноценный локальный pipeline индексации документов:

```text
выбор корпуса → извлечение текста → нормализация → 2 стратегии chunking
→ embeddings → SQLite → проверка индекса → отчёт сравнения
```

Итог должен быть не отдельным учебным скриптом, а частью текущего проекта:

- Python-компонент продолжает существующую архитектуру локальных MCP-сервисов;
- macOS-приложение позволяет выбрать папку, запустить индексацию и увидеть результат;
- индекс, embeddings и метаданные хранятся локально;
- обе стратегии строятся за один запуск над одним и тем же corpus snapshot;
- результат пригоден для следующих дней RAG: retrieval, citations и reranking.

## Что уже есть в проекте

- macOS target `AIAdventMac` на SwiftUI;
- три локальных FastMCP-сервера и `MultiMCPToolService`;
- Python package в `MCPServer/`, pytest и HTTP smoke tests;
- локальный output-каталог `MCPServer/output/`, исключённый из Git;
- tracked-корпус проекта из `.swift`, `.py` и `.md`: около **32 800 слов**, то есть требование 20–30 страниц выполнено с большим запасом;
- OpenAI API key сейчас вводится в UI, но отдельного локального embedding runtime нет;
- Ollama на машине сейчас не установлен.

## Предлагаемый результат

После запуска создаётся каталог:

```text
MCPServer/output/document-index/
├── aiadvent-index.sqlite3
├── chunking-comparison.md
├── index-manifest.json
└── chunks-preview.jsonl
```

Назначение файлов:

- `aiadvent-index.sqlite3` — основной индекс: документы, чанки, embeddings и сведения о запуске;
- `chunking-comparison.md` — читаемое сравнение fixed и structural chunking;
- `index-manifest.json` — параметры воспроизводимости: corpus root, фильтры, model, dimension, размеры chunking, время и counts;
- `chunks-preview.jsonl` — небольшая inspectable-выборка без полного дублирования всех embeddings.

Runtime-артефакты остаются вне Git. В репозиторий входят код, тесты, README и небольшой evaluation-набор.

## Архитектура

```mermaid
flowchart LR
    UI["AIAdventMac: Document Index"] --> Client["DocumentIndexClient"]
    Client --> MCP["Indexing MCP :8003"]
    MCP --> Loader["Document loaders"]
    Loader --> Fixed["Fixed-size chunker"]
    Loader --> Structural["Structure-aware chunker"]
    Fixed --> Embedder["Embedding provider"]
    Structural --> Embedder
    Embedder --> DB["SQLite index"]
    DB --> Eval["Comparison evaluator"]
    Eval --> UI
    Eval --> Report["Markdown + manifest"]
```

### Почему отдельный Indexing MCP

Индексация — отдельная ответственность: она читает локальные документы, создаёт много embeddings и пишет собственные артефакты. Её не следует смешивать с `Documents MCP`, который сейчас детерминированно преобразует уже переданный текст и ничего не сохраняет.

Предлагаемый endpoint:

```text
http://127.0.0.1:8003/mcp
```

Предлагаемые tools:

- `build_index` — построить обе стратегии и сформировать артефакты;
- `get_index_summary` — вернуть сведения о последнем успешном индексе;
- `inspect_chunks` — вернуть несколько чанков выбранной стратегии без embeddings;
- `compare_chunking` — вернуть сохранённое сравнение или структурированную статистику.

`build_index` выполняется только по явному действию пользователя. Mac UI вызывает его напрямую через локальный MCP client; при включённой общей MCP orchestration те же tools могут быть доступны агенту под именами `indexing__...`.

## Corpus и загрузка документов

### Corpus по умолчанию

Использовать корень текущего репозитория AIAdvent и индексировать tracked/разрешённые типы:

- Markdown: `.md`;
- plain text: `.txt`;
- Swift: `.swift`;
- Python: `.py`;
- PDF: `.pdf` с извлекаемым текстовым слоем.

Папки и файлы, которые обязательно исключаются:

```text
.git, .build, DerivedData, build, .venv, __pycache__, Pods,
xcuserdata, *.sqlite3, *.db, generated output и бинарные файлы
```

В UI пользователь сможет выбрать другой root через `NSOpenPanel`. Все `source` в индексе хранятся как относительные POSIX paths от выбранного root; абсолютный путь остаётся только в metadata запуска и не попадает в embedding text.

### Нормализация

- декодировать текст как UTF-8 с понятной ошибкой/skip reason;
- нормализовать line endings;
- не удалять fenced code blocks: для проектного RAG это полезный сигнал;
- для Markdown убрать только front matter и служебные HTML-комментарии;
- для PDF извлекать текст по страницам и сохранять номер страницы;
- не выполнять OCR в первой версии;
- записывать пропущенные/пустые/нечитаемые документы в отчёт, а не терять молча.

### Модель документа

```python
Document(
    document_id: str,
    source: str,
    file_name: str,
    title: str,
    document_type: str,
    text: str,
    content_sha256: str,
    size_bytes: int,
    word_count: int,
    page_count: int | None,
)
```

`document_id` и hash позволяют в будущем перейти к incremental reindexing без изменения формата.

## Метаданные чанка

Обязательные поля задания:

- `source`;
- `title` / `file`;
- `section`;
- `chunk_id`.

Дополнительно сохранить:

- `document_id`;
- `strategy` (`fixed` или `structural`);
- `document_type`;
- `chunk_index`;
- `start_offset`, `end_offset`;
- `word_count`, `char_count`;
- `page_number` для PDF;
- `content_sha256`;
- `embedding_model`, `embedding_dimension` через связь с run/embedding.

`chunk_id` должен быть детерминированным, например первые 20 символов SHA-256 от:

```text
corpus_id | document_id | strategy | section | start_offset | end_offset | chunk_text_hash
```

Это обеспечивает уникальность, повторяемость и отсутствие конфликтов между стратегиями.

## Стратегия 1: fixed-size chunking

Базовые параметры:

- размер: 220 слов;
- overlap: 40 слов;
- шаг: 180 слов;
- границу по возможности сдвигать назад к концу предложения, но не более чем на небольшой допуск;
- последний короткий chunk не отбрасывать;
- `section` определять по ближайшему предшествующему heading/declaration, когда это возможно.

Эта стратегия нужна как стабильный baseline: размеры предсказуемы, но смысловые границы могут разрываться.

Параметры должны приходить в build config и сохраняться в `index_runs`, а не быть спрятаны в коде.

## Стратегия 2: structure-aware chunking

Правила зависят от типа документа:

- Markdown — иерархия `H1…H6`, section path вида `Architecture / MCP routing`;
- Swift — top-level types/extensions и функции; внутри type — методы/свойства, если блок слишком велик;
- Python — module, `class`, `def` и `async def`;
- PDF — страницы, распознанные заголовки и абзацные блоки;
- TXT — абзацы и пустые строки;
- неизвестная/слабая структура — безопасный fallback на fixed-size.

Структурный chunk должен сохранять heading/declaration в тексте чанка. Слишком большие секции делятся по абзацам или строкам кода до заданного максимума; слишком маленькие соседние блоки одного section могут объединяться.

Предлагаемые пределы:

- target: 120–260 слов;
- hard maximum: 320 слов;
- overlap при sub-split: 30 слов;
- один chunk никогда не пересекает границу файла.

Swift/Python разбор первой версии можно сделать детерминированным line-based parser с тестами. Подключать тяжёлый AST/parser только ради Day 21 не требуется.

## Embeddings

Создать интерфейс `EmbeddingProvider`, чтобы storage и chunking не зависели от поставщика:

```python
class EmbeddingProvider(Protocol):
    model_name: str
    dimension: int
    async def embed_batch(self, texts: list[str]) -> list[list[float]]: ...
```

Варианты production provider:

1. **Ollama, локально** — рекомендуемый вариант для учебной задачи: документы не покидают Mac, нет стоимости API, но потребуется установить Ollama и модель.
2. **OpenAI embeddings** — меньше локальных требований и хорошо соответствует текущему стеку, но нужен отдельный безопасный способ передать API key серверу, есть стоимость и отправка кода во внешний API.

Независимо от выбора:

- embeddings должны быть настоящими семантическими векторами, не hash/bag-of-words заглушкой;
- отправлять чанки batch-ами;
- проверять одинаковую dimension для всего run;
- L2-нормализовать векторы либо явно хранить normalization contract;
- иметь retry/backoff и понятную ошибку provider unavailable;
- в тестах использовать deterministic fake embedder без сети;
- не смешивать embeddings разных моделей в одном run;
- прерванный build не должен становиться `active` индексом.

## SQLite

Для Day 21 выбрать SQLite, а не FAISS:

- формат уже знаком проекту и легко проверяется;
- удобно хранить embeddings и метаданные атомарно;
- одна база может содержать обе стратегии;
- объём текущего корпуса позволяет cosine scan в evaluation;
- позже можно добавить vector extension/FAISS без изменения моделей документов и чанков.

Предлагаемая схема:

```sql
CREATE TABLE index_runs (
    run_id TEXT PRIMARY KEY,
    status TEXT NOT NULL,
    corpus_root TEXT NOT NULL,
    corpus_id TEXT NOT NULL,
    embedding_provider TEXT NOT NULL,
    embedding_model TEXT NOT NULL,
    embedding_dimension INTEGER,
    config_json TEXT NOT NULL,
    started_at TEXT NOT NULL,
    completed_at TEXT
);

CREATE TABLE documents (
    run_id TEXT NOT NULL,
    document_id TEXT NOT NULL,
    source TEXT NOT NULL,
    file_name TEXT NOT NULL,
    title TEXT NOT NULL,
    document_type TEXT NOT NULL,
    content_sha256 TEXT NOT NULL,
    word_count INTEGER NOT NULL,
    char_count INTEGER NOT NULL,
    page_count INTEGER,
    load_status TEXT NOT NULL,
    error_message TEXT,
    PRIMARY KEY (run_id, document_id)
);

CREATE TABLE chunks (
    run_id TEXT NOT NULL,
    chunk_id TEXT NOT NULL,
    document_id TEXT NOT NULL,
    strategy TEXT NOT NULL,
    source TEXT NOT NULL,
    file_name TEXT NOT NULL,
    title TEXT NOT NULL,
    section TEXT NOT NULL,
    chunk_index INTEGER NOT NULL,
    start_offset INTEGER NOT NULL,
    end_offset INTEGER NOT NULL,
    page_number INTEGER,
    word_count INTEGER NOT NULL,
    char_count INTEGER NOT NULL,
    text TEXT NOT NULL,
    metadata_json TEXT NOT NULL,
    PRIMARY KEY (run_id, chunk_id)
);

CREATE TABLE embeddings (
    run_id TEXT NOT NULL,
    chunk_id TEXT NOT NULL,
    dimension INTEGER NOT NULL,
    vector_blob BLOB NOT NULL,
    vector_norm REAL NOT NULL,
    PRIMARY KEY (run_id, chunk_id)
);
```

Вектор хранится как little-endian Float32 BLOB. После записи pipeline закрывает и повторно открывает БД, проверяет counts, foreign keys, dimension и lossless round-trip контрольного вектора.

## Сравнение стратегий

Просто сравнить количество чанков недостаточно. Отчёт должен содержать два уровня оценки.

### Статистика

Для каждой стратегии:

- documents/chunks count;
- min, mean, median, p95 и max размера;
- доля слишком коротких и слишком длинных чанков;
- суммарный объём текста с учётом overlap;
- среднее chunks per document;
- количество уникальных sections;
- embedding time и полный build time;
- размер данных/индекса;
- несколько side-by-side примеров из одинаковых source.

### Retrieval-based evaluation

Добавить tracked-файл с 8–12 вопросами по самому AIAdvent и ожидаемыми source/section. Например:

- где регистрируются MCP endpoints;
- как qualified tool name преобразуется в route;
- где хранятся memory entries;
- как устроен цикл tool calls;
- какой экран macOS показывает memory layers.

Для каждого вопроса построить embedding той же моделью, выполнить cosine search отдельно по обеим стратегиям и посчитать:

- Recall@3;
- MRR;
- top-1 expected-source accuracy.

Это evaluation-only retrieval для честного сравнения Day 21. Пользовательский RAG search и подмешивание найденного контекста в chat остаются следующей задачей.

## macOS UI

Добавить sheet или отдельный destination `Document Index` только в macOS target.

Минимальный интерфейс:

- выбранная corpus folder;
- поддерживаемые расширения и exclude summary;
- embedding provider/model status;
- параметры fixed size/overlap и structural max size;
- кнопка `Build both indexes`;
- progress: loading → chunking → embedding → storing → evaluating;
- cancel, который не активирует частичный run;
- результат: documents, words, chunks по стратегиям, duration и artifact paths;
- таблица сравнения и несколько preview chunks;
- кнопка открытия папки с артефактами в Finder.

Во время build UI не должен блокировать main actor. Состояние оформить отдельными моделями `DocumentIndexState` / `DocumentIndexSummary`, а не добавлять ещё десятки полей непосредственно в `Agent`.

API key не записывать в SQLite, manifest, логи или MCP arguments. Если выбран OpenAI provider, вопрос безопасной передачи ключа решается отдельно до реализации.

## Предлагаемая структура файлов

```text
MCPServer/src/indexing_mcp_server/
├── __init__.py
├── server.py
├── models.py
├── loaders.py
├── chunkers.py
├── embedders.py
├── storage.py
├── evaluator.py
├── report.py
└── pipeline.py

MCPServer/tests/
├── fixtures/indexing_corpus/
├── test_indexing_loaders.py
├── test_indexing_chunkers.py
├── test_indexing_storage.py
├── test_indexing_pipeline.py
└── test_indexing_server.py

MCPServer/evaluation/
└── aiadvent-questions.json

AIAdvent/Mac/
├── DocumentIndexClient.swift
├── DocumentIndexModels.swift
└── DocumentIndexView.swift
```

Также потребуется обновить:

- `MCPServer/pyproject.toml` и `uv.lock`;
- `MCPServer/README.md`;
- `AIAdvent/Mac/AIAdventMacApp.swift`;
- `AIAdvent/Mac/AIAdventDesktopView.swift`;
- `MCPServer/tests/test_servers.py`;
- multi-server smoke script и Swift router smoke test при регистрации четвёртого MCP.

## Этапы реализации

### Этап 1. Контракт и corpus

- утвердить embedding provider и UI scope;
- добавить модели build config/document/chunk/run;
- реализовать scan/excludes и loaders;
- зафиксировать corpus statistics и skip report.

Результат: реальный AIAdvent corpus детерминированно загружается и превышает минимальный объём.

### Этап 2. Chunking

- общий интерфейс стратегии;
- fixed-size с overlap;
- structure-aware для Markdown, Swift, Python, PDF/TXT;
- стабильные IDs и полные metadata;
- unit tests на границы, oversized sections, code fences и пустые документы.

Результат: один corpus создаёт два независимых и воспроизводимых набора чанков.

### Этап 3. Embeddings и SQLite

- production и fake providers;
- batching, progress, retries и cancellation;
- транзакционная запись SQLite;
- индексы по `run_id`, `strategy`, `source`, `section`;
- reopen/round-trip verification.

Результат: локальная БД содержит реальные embeddings обеих стратегий и всю metadata.

### Этап 4. Comparison

- статистические метрики;
- evaluation questions и cosine search;
- Recall@3/MRR/top-1;
- Markdown report, manifest и JSONL preview.

Результат: различие стратегий доказано цифрами и конкретными примерами.

### Этап 5. MCP и macOS

- четвёртый FastMCP endpoint;
- direct `DocumentIndexClient` для UI;
- регистрация tools в multi-MCP catalog;
- `DocumentIndexView`, progress/error/cancel и summary;
- Finder integration.

Результат: индекс строится и проверяется из AIAdventMac, а не только из терминала.

### Этап 6. Проверка и документация

- полный pytest suite;
- protocol-level tests tools/list и tools/call;
- HTTP smoke build на fixture corpus без внешнего embedding provider;
- реальный build по AIAdvent corpus;
- проверка SQLite запросами и generated report;
- `AIAdventMac` build;
- регрессия существующих трёх MCP-серверов;
- README с командами установки, запуска и воспроизведения результата.

## Acceptance criteria

- индексируется реальный корпус минимум 20–30 страниц; отчёт показывает фактический объём;
- поддерживаются `.md`, `.txt`, `.swift`, `.py` и text-based `.pdf`;
- обе стратегии применены к одному snapshot корпуса;
- fixed strategy имеет размер и overlap;
- structural strategy учитывает headings/declarations/pages и ограничивает oversized sections;
- каждый chunk содержит `source`, `title/file`, `section`, `chunk_id` и strategy;
- все непустые chunks имеют real embedding одной модели и одной dimension;
- SQLite содержит документы, чанки, Float32 embeddings и run metadata;
- база успешно переоткрывается, counts и контрольный vector совпадают;
- отчёт сравнивает distribution metrics и retrieval quality;
- частично завершённый/отменённый run не становится активным;
- unit/integration/smoke tests проходят;
- `AIAdventMac` собирается и показывает итог build;
- существующие memory, task-state и multi-MCP сценарии не сломаны;
- generated index и пользовательские документы не коммитятся.

## Что сознательно не входит в Day 21

- ответ модели с автоматически подставленным RAG context;
- полноценный пользовательский semantic search screen;
- reranking и hybrid BM25/vector search;
- OCR сканированных PDF;
- file-system watcher и автоматический incremental reindex;
- FAISS/SQLite vector extension для больших корпусов;
- sandbox bookmarks между перезапусками приложения.

При этом схема уже оставляет путь к этим функциям без полной переделки индекса.

## Что использовано из примеров

- [AlDtoll/ai-challenge](https://github.com/AlDtoll/ai-challenge/tree/week5/day1/week5/day1) — две стратегии в одной SQLite-базе, стабильные metadata и Recall@3/MRR;
- [alexadler9/agent-playground](https://github.com/alexadler9/agent-playground/tree/rag-indexing) — provider abstraction, structure-aware разбор Markdown/кода и воспроизводимый JSON index;
- [ArtemBotnev/ai-rag](https://github.com/ArtemBotnev/ai-rag) — Ollama embeddings и отдельный сравнительный отчёт;
- [StrixG/learnrag](https://github.com/StrixG/learnrag/tree/day21) — batching/retry, Float32 SQLite BLOB и round-trip verification;
- [kan135/advent_day_21](https://github.com/kan135/advent_day_21) — production-style разделение loader/chunker/embedder/storage/use case и inspectable GUI.

Код из примеров не копируется; используются только архитектурные ориентиры.

## Вопросы перед реализацией

1. **Embeddings:** делать полностью локально через Ollama (рекомендую для privacy/local-first) или использовать OpenAI embeddings с текущим API key?
2. **macOS scope:** сразу реализовать полноценный `Document Index` sheet с выбором папки/progress/comparison (рекомендую) или ограничить Day 21 Python CLI + MCP tools и добавить UI позже?
3. **Corpus:** считать основной демонстрацией текущий репозиторий AIAdvent (рекомендую), оставив выбор другой папки опцией, или вы хотите индексировать конкретный внешний набор документов/PDF?

