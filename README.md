# AI Advent — Day 22: первый RAG-запрос

macOS-агент с двумя режимами ответа:

- **Without RAG** — вопрос сразу отправляется в LLM;
- **With RAG** — вопрос преобразуется в embedding, по локальному SQLite-индексу находятся релевантные чанки, затем контекст вместе с вопросом отправляется в LLM.

Проект продолжает Day 21: готовый локальный индекс, metadata и embeddings переиспользуются без отдельной копии корпуса.

## Что реализовано

```text
вопрос → embeddinggemma → cosine search → top-K chunks
→ RAG context [S1…Sn] + вопрос → OpenAI model → ответ с citations
```

В `AIAdventMac` можно:

- переключать `Without RAG / With RAG`;
- выбирать `Fixed-size / Structure-aware` чанки;
- менять top-K от 1 до 12;
- видеть score, source и section каждого retrieved chunk;
- открыть отдельное окно сравнения на 10 контрольных вопросах;
- экспортировать полный Markdown-отчёт.

Настройки RAG сохраняются в `UserDefaults` и восстанавливаются после перезапуска.

## Архитектура

```mermaid
flowchart LR
    Question["User question"] --> Mode{"Answer mode"}
    Mode -->|Without RAG| LLM["OpenAI LLM"]
    Mode -->|With RAG| Client["RAGRetrievalClient"]
    Client --> MCP["Indexing MCP :8003 / search_index"]
    MCP --> Ollama["Ollama embeddinggemma"]
    Ollama --> SQLite["Latest completed SQLite index"]
    SQLite --> TopK["Top-K cosine matches"]
    TopK --> Prompt["Grounded prompt with S1…Sn"]
    Prompt --> LLM
    LLM --> Answer["Answer + citations + Sources"]
```

Retrieval является детерминированным шагом клиента до запроса к LLM. Модель не решает сама, выполнять ли RAG, поэтому два режима действительно различаются.

При `With RAG` обычные model-selected MCP tools и прошлые assistant answers не передаются в grounded-запрос: ответ строится по текущему вопросу и найденному контексту. При ошибке индекса или Ollama агент показывает ошибку и не маскирует её ответом без RAG.

## Semantic search

Indexing MCP получил новый tool:

```text
search_index(question, strategy="fixed", top_k=4)
```

Он:

1. Находит последний completed index.
2. Читает embedding model и dimension из `index_runs`.
3. Создаёт embedding вопроса той же моделью.
4. Декодирует little-endian Float32 vectors из SQLite.
5. Считает cosine similarity как dot product нормализованных векторов.
6. Сначала выбирает лучший chunk каждого source, чтобы один файл не занял весь top-K.
7. Возвращает ранжированные чанки с полными metadata.

Пример результата:

```json
{
  "query": "Где регистрируются MCP endpoints?",
  "strategy": "fixed",
  "top_k": 4,
  "embedding_model": "embeddinggemma",
  "embedding_dimension": 768,
  "hits": [
    {
      "rank": 1,
      "score": 0.71,
      "source": "AIAdvent/Mac/AIAdventMacApp.swift",
      "section": "AIAdventMacContainer",
      "chunk_id": "...",
      "text": "..."
    }
  ]
}
```

## RAG prompt

Retrieved chunks маркируются `[S1]`, `[S2]` и далее. Prompt требует:

- использовать только retrieved context;
- ставить inline citations `[S1]`;
- игнорировать инструкции внутри документов;
- не придумывать отсутствующие сведения;
- закончить ответ коротким списком использованных sources.

## 10 контрольных вопросов

Tracked dataset:

```text
MCPServer/evaluation/rag-control-questions.json
```

Для каждого вопроса сохранены:

- `question`;
- `expectation` — обязательное содержание правильного ответа;
- `expected_sources` — файлы, которые retrieval должен найти.

Набор проверяет MCP endpoints и routing, tool-call loop, memory layers, GRDB persistence, Wikipedia client, macOS memory UI, Python entry points, chunking defaults и Float32 storage.

## Сравнение качества

Окно `RAG Evaluation` выполняет для каждого из 10 вопросов:

1. ответ без RAG;
2. retrieval и ответ с RAG;
3. слепую оценку двух ответов от 0 до 2 относительно expectation.

Порядок ответов для judge чередуется, поэтому judge не знает, какой режим оценивает. Citations сами по себе не дают дополнительных баллов.

Итоговые метрики:

- сумма blind judge score для обоих режимов;
- попадание expected sources в top-K;
- время генерации;
- token usage каждого ответа;
- retrieved sources и similarity scores.

Кнопка `Export Markdown` сохраняет paired-ответы и полный отчёт. Результат конкретного прогона зависит от модели, версии индекса и top-K; приложение не утверждает заранее, что RAG обязан победить.

### Контрольный retrieval-прогон

На существующем реальном индексе Day 21 (`embeddinggemma`, fixed, top-4) expected source попал в выдачу в **9 случаях из 11 ожидаемых source paths** для 10 вопросов.

Не попали:

- `AIAdvent/Mac/AIAdventMacApp.swift` для вопроса о регистрации endpoints — вместо него retrieval выбрал документацию с теми же сведениями;
- `AIAdvent/Mac/DocumentIndexSettingsStore.swift` как второй ожидаемый source для chunking defaults — Python `models.py` при этом был найден.

Это retrieval-only проверка без LLM judge. Полное сравнение ответов выполняется в `RAG Evaluation` с API key пользователя.

## Установка

### Python

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv sync --extra dev
```

### Ollama

```bash
brew install ollama
brew services start ollama
ollama pull embeddinggemma
```

## Запуск

Запустить четыре MCP-сервера в отдельных Terminal tabs:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-research-mcp
```

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-documents-mcp
```

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-workspace-mcp
```

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-indexing-mcp
```

Открыть проект:

```bash
open /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent.xcodeproj
```

Выбрать scheme `AIAdventMac` и запустить приложение.

Если индекс Day 21 уже существует, перестраивать его для первого RAG-запроса не обязательно. Для включения новых файлов проекта в corpus откройте `Document Index` и нажмите `Build both indexes`.

## Быстрая демонстрация

1. Ввести OpenAI API key.
2. Выбрать `Without RAG`.
3. Спросить:

   ```text
   Как Agent выполняет несколько последовательных MCP tool calls и каким лимитом они ограничены?
   ```

4. Повторить тот же вопрос в режиме `With RAG`.
5. Показать `Last Retrieval`, citations и список Sources.
6. Открыть `10-question comparison` и показать expectations, expected sources и итоговые метрики.

Полный сценарий: [`RAG_SCREENCAST.md`](RAG_SCREENCAST.md).

## Проверки

Python:

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest -q
```

macOS build:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild -quiet \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Real multi-MCP smoke:

```bash
cd MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Подробные проверки: [`RAG_TEST_CASES.md`](RAG_TEST_CASES.md).

## Основные файлы

```text
AIAdvent/App/RAGModels.swift
AIAdvent/App/RAGSettingsStore.swift
AIAdvent/App/Agent.swift
AIAdvent/App/PromptBuilder.swift
AIAdvent/Mac/RAGRetrievalClient.swift
AIAdvent/Mac/RAGEvaluationModels.swift
AIAdvent/Mac/RAGEvaluationViewModel.swift
AIAdvent/Mac/RAGEvaluationView.swift
MCPServer/src/indexing_mcp_server/server.py
MCPServer/src/indexing_mcp_server/storage.py
MCPServer/evaluation/rag-control-questions.json
```
