# Handoff context

Актуально на 6 июля 2026 года, timezone Asia/Nicosia.

## Репозиторий

```text
Workspace: /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
Branch: task/day25
Base commit: 54a5df0 Day 24 done
```

Изменения Дня 25 находятся в рабочем дереве и пока не закоммичены.

## Задача

День 25: production-like мини-чат, который сохраняет историю, выполняет RAG на каждом ходе, всегда выводит источники и ведёт память задачи:

- цель диалога;
- уточнения;
- ограничения;
- пользовательские термины.

Также нужны два длинных сценария по 10–15 сообщений, README, тест-кейсы и сценарий скринкаста.

## Реализация

### Новый режим

В `RAGMode` добавлен `Memory RAG Chat`.

Он включает:

```text
task memory update + standalone search query
→ enhanced retrieval
→ grounded answer
→ verified sources and exact quotes
```

Режимы Дней 22–24 сохранены.

### Память задачи

Файлы:

```text
AIAdvent/App/ConversationTaskMemory.swift
AIAdvent/App/ConversationTaskMemoryRepository.swift
AIAdvent/App/ConversationTaskMemoryUpdater.swift
```

Модель состояния:

```text
goal
clarifications[]
constraints[]
terms[{term, meaning}]
revision
branchID
```

Один OpenAI-вызов одновременно обновляет полный снимок памяти и возвращает самостоятельный `search_query`. При ошибке JSON выполняется одна попытка исправления, затем безопасный fallback сохраняет предыдущее состояние.

Память хранится в SQLite-таблице `conversation_task_memory`. Добавлена миграция в `PersistentStore.swift`.

### Интеграция Agent

Перед retrieval в режиме `Memory RAG Chat`:

1. берутся последние сообщения текущей ветки;
2. обновляется task memory;
3. состояние сохраняется;
4. `search_query` отправляется в Indexing MCP;
5. `GroundedRAGAnswerGenerator` получает историю и task memory;
6. факты всё равно разрешено брать только из retrieved chunks.

История уже сохранялась в `chat_messages`; теперь она используется вместе с постоянным task state.

`Clear` удаляет всю conversation task memory. `Reset task memory` удаляет только состояние активной ветки. При создании Branch A/B память копируется и затем меняется независимо.

### Интерфейс

В `AIAdventDesktopView`:

- доступен `Memory RAG Chat`;
- добавлен раздел `Task Memory`;
- видны revision, goal, clarifications, constraints и terms;
- добавлена кнопка `Reset task memory`;
- добавлена кнопка `Open memory chat check`.

### Два длинных сценария

Файл:

```text
AIAdvent/Mac/MemoryChatEvaluationView.swift
```

Окно `Memory RAG Scenarios` запускает два изолированных сценария по 10 сообщений:

1. выбор fixed/structural chunking с терминами F/S;
2. архитектура MCP с терминами «владелец»/«маршрут».

На каждом из 20 ходов реально выполняются update memory, local retrieval и grounded answer. Метрики:

- sources 20/20;
- quotes 20/20;
- revision 10/10 в каждом сценарии;
- контрольные значения сохранены в финальной памяти;
- отсутствие refusals.

Проверка использует 40 OpenAI-вызовов и может идти несколько минут.

### Детерминированный smoke

Файл:

```text
MCPServer/tests/ConversationTaskMemorySmoke.swift
```

Он прогоняет два сценария × 10 обновлений без сети и на каждом ходе проверяет grounded response с источником и цитатой.

Команда уже прошла:

```text
Conversation task memory: 2 scenarios × 10 turns passed
```

### Документация

```text
README.md
MEMORY_RAG_TEST_CASES.md
MEMORY_RAG_SCREENCAST.md
```

Сценарий содержит точные сообщения, контрольные точки и инструкции по открытию `Last Retrieval`, `Task Memory` и окна двух сценариев.

## Ещё проверить перед завершением

- macOS build после последних документационных и тестовых изменений;
- iOS build;
- 37 Python tests;
- Grounded RAG smoke;
- Conversation task memory smoke;
- real multi-server smoke;
- четыре процесса на портах 8000–8003;
- `git diff --check`.

## Неочевидные детали

- OpenAI используется для обновления памяти/поискового запроса и для ответа.
- Ollama `embeddinggemma` используется для локального поиска.
- История и task memory помогают понять намерение, но не являются factual evidence.
- Источники и цитаты проходят валидатор Дня 24.
- Длинные evaluation-сценарии изолированы и не записываются в основной чат или SQLite.
- `MCPServer/output/` ignored by Git; локальный индекс не входит в commit.
