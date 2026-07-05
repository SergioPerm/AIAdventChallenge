# AI Advent — Day 23: query rewrite, фильтрация и reranking

Улучшенный RAG для macOS-агента AIAdvent.

Day 23 добавляет второй retrieval-этап после cosine search:

```text
вопрос → query rewrite → top-12 cosine candidates
→ similarity threshold → heuristic reranker → top-4 context → LLM
```

Day 21 отвечает за локальный индекс, Day 22 — за первый RAG-запрос, Day 23 — за качество и наблюдаемость retrieval.

## Три режима агента

- **Without RAG** — вопрос сразу отправляется в OpenAI;
- **Basic RAG** — исходный вопрос embedded через Ollama, затем используется cosine top-K из Day 22;
- **Enhanced RAG** — OpenAI переписывает поисковый запрос, Ollama получает расширенный набор кандидатов, затем применяются threshold и heuristic reranking.

Исходный вопрос никогда не заменяется rewritten query при генерации ответа. Rewrite используется только для document retrieval.

## Enhanced RAG pipeline

```mermaid
flowchart LR
    Question["Original question"] --> Rewrite["OpenAI query rewrite"]
    Rewrite --> Embed["Ollama embeddinggemma"]
    Embed --> SQLite["SQLite cosine search"]
    SQLite --> Candidates["Top-12 candidates"]
    Candidates --> Threshold["Similarity ≥ 0.40"]
    Threshold --> Reranker["Heuristic reranker"]
    Reranker --> Diversity["Source diversity"]
    Diversity --> Final["Top-4 chunks"]
    Final --> Prompt["Original question + grounded context"]
    Prompt --> LLM["OpenAI answer"]
```

### Query rewrite

Отдельный OpenAI-запрос превращает текущий вопрос в один самостоятельный semantic-search query.

Rewrite должен:

- разрешать ссылки на предыдущий диалог;
- сохранять filenames, type/function names и другие identifiers;
- сохранять числа и названия продуктов;
- не отвечать на вопрос;
- возвращать только поисковую формулировку.

Если rewrite не удался, Enhanced RAG показывает ошибку и не маскирует её Basic RAG fallback.

### Candidate retrieval

Indexing MCP создаёт embedding rewritten query той же моделью и dimension, что использовались при построении latest completed index.

Настройки по умолчанию:

```text
strategy              fixed
candidate_k           12
similarity_threshold  0.40
top_k                 4
```

### Similarity filtering

Кандидат проходит первый фильтр, только если:

```text
cosine similarity >= similarity_threshold
```

Отфильтрованный chunk сохраняется в trace вместе с точной причиной:

```text
similarity 0.3725 < threshold 0.4000
```

### Heuristic reranker

Для прошедших threshold кандидатов рассчитываются:

- `similarity_score` — cosine similarity;
- `lexical_score` — доля значимых query tokens в chunk text;
- `metadata_score` — совпадения в source, filename, title и section.

Итог:

```text
rerank_score = 0.85 × cosine
             + 0.10 × lexical coverage
             + 0.05 × metadata coverage
```

После сортировки сначала выбирается лучший chunk каждого source. Второй chunk одного файла добавляется только при нехватке уникальных sources.

## Почему threshold равен 0.40

Порог откалиброван на реальном индексе `embeddinggemma`, fixed strategy, 10 контрольных вопросах и 11 expected source paths.

| Threshold | Expected sources | Среднее прошло threshold | Среднее final |
|---:|---:|---:|---:|
| 0.35 | 9/11 | 12.0 | 4.0 |
| **0.40** | **9/11** | **11.4** | **4.0** |
| 0.45 | 8/11 | 7.3 | 3.6 |
| 0.50 | 3/11 | 2.2 | 2.0 |

`0.40` — консервативный default: он отсекает слабые результаты, не ухудшая expected-source coverage относительно Basic RAG. Пользователь может менять threshold в UI.

Это retrieval-only измерение без OpenAI rewrite. Полное сравнение с rewrite выполняется в приложении с API key пользователя.

## Indexing MCP

Tool `search_index` теперь поддерживает:

```text
question
original_question
retrieval_mode: basic | enhanced
strategy: fixed | structural
candidate_k
top_k
similarity_threshold
```

Ответ содержит:

- original и retrieval query;
- количество candidates до фильтра;
- количество прошедших threshold;
- финальные hits;
- filtered candidates;
- cosine, lexical, metadata и final score;
- причину удаления каждого chunk;
- source, section, chunk ID и text.

## macOS UI

В секции `RAG` доступны:

- выбор трёх режимов;
- chunk strategy;
- `Candidates before`;
- `Top-K after`;
- `Similarity threshold`.

`Last Retrieval` показывает:

```text
original question
rewritten query
12 candidates → 11 passed → 4 final
```

Для каждого финального chunk видны cosine, lexical, metadata и final score. Disclosure `Filtered out` показывает удалённые кандидаты и причины.

Настройки автоматически сохраняются в `UserDefaults`.

## Сравнение режимов

Day 22 comparison остаётся доступным:

```text
Without RAG vs Basic RAG
```

Новое окно `Reranking Evaluation` выполняет:

```text
Basic RAG vs Enhanced RAG
```

На каждом из 10 tracked-вопросов выполняются:

1. Basic retrieval и ответ;
2. query rewrite;
3. Enhanced retrieval и ответ;
4. blind judge обоих ответов по шкале 0–2.

Метрики:

- blind judge score;
- expected-source coverage;
- candidates до и после threshold;
- количество filtered chunks;
- empty-context rate;
- latency и token usage;
- rewritten queries и paired answers.

Markdown-отчёт экспортируется кнопкой `Export Markdown`.

Контрольный набор:

```text
MCPServer/evaluation/rag-control-questions.json
```

## Установка и запуск

### Ollama

```bash
brew services start ollama
ollama pull embeddinggemma
```

### MCP-серверы

В четырёх Terminal tabs:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

```bash
.venv/bin/uv run aiadvent-research-mcp
.venv/bin/uv run aiadvent-documents-mcp
.venv/bin/uv run aiadvent-workspace-mcp
.venv/bin/uv run aiadvent-indexing-mcp
```

Каждую команду запускать в отдельной вкладке.

### Приложение

```bash
open /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent.xcodeproj
```

Выбрать scheme `AIAdventMac`.

## Быстрая демонстрация

1. Выбрать `Basic RAG`.
2. Задать проектный вопрос и показать обычный top-4.
3. Выбрать `Enhanced RAG`.
4. Установить `Candidates before = 12`, `Top-K after = 4`, `Threshold = 0.40`.
5. Повторить тот же вопрос.
6. Показать rewritten query, flow `12 → N → 4`, score breakdown и filtered candidates.
7. Открыть `Reranking Evaluation` и показать paired comparison.

Полная инструкция: [`RERANKING_SCREENCAST.md`](RERANKING_SCREENCAST.md).

## Проверки

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest -q
```

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild -quiet \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

```bash
cd MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Подробно: [`RERANKING_TEST_CASES.md`](RERANKING_TEST_CASES.md).

## Основные файлы

```text
AIAdvent/App/RAGModels.swift
AIAdvent/App/RAGQueryRewriter.swift
AIAdvent/App/RAGSettingsStore.swift
AIAdvent/App/Agent.swift
AIAdvent/Mac/RAGRetrievalClient.swift
AIAdvent/Mac/RerankingEvaluationModels.swift
AIAdvent/Mac/RerankingEvaluationViewModel.swift
AIAdvent/Mac/RerankingEvaluationView.swift
MCPServer/src/indexing_mcp_server/retrieval.py
MCPServer/src/indexing_mcp_server/storage.py
MCPServer/src/indexing_mcp_server/server.py
```
