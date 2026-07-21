# AI Advent — День 31: ассистент разработчика

## День 33 — ассистент поддержки пользователей

В macOS-чате появился режим **Day 33 — User Support Assistant**. Команда
`/support <ticket-id> <вопрос>` получает контекст синтетического обращения через
read-only Support CRM MCP, ищет инструкции только в support knowledge base и
возвращает ответ с проверяемыми RAG-источниками. Детали и запуск:
[`DAY_33_USER_SUPPORT_ASSISTANT.md`](DAY_33_USER_SUPPORT_ASSISTANT.md).
Сценарий записи: [`DAY_33_USER_SUPPORT_ASSISTANT_SCREENCAST.md`](DAY_33_USER_SUPPORT_ASSISTANT_SCREENCAST.md).

## День 34 — ассистент для работы с файлами проекта

В macOS-чате появился режим **Day 34 — Project File Assistant**. Он получает
цель уровня проекта, самостоятельно ищет и читает подходящие файлы через
Project File MCP, а при явной просьбе создать отчёт записывает Markdown только
в `docs/generated/` и показывает unified diff. Подробности:
[`DAY_34_PROJECT_FILE_ASSISTANT.md`](DAY_34_PROJECT_FILE_ASSISTANT.md).
Сценарий записи: [`DAY_34_PROJECT_FILE_ASSISTANT_SCREENCAST.md`](DAY_34_PROJECT_FILE_ASSISTANT_SCREENCAST.md).

## День 35 — подготовка релиза

В macOS-чате появился режим **Day 35 — Release Readiness**. Он собирает
проверяемое состояние настоящего локального репозитория, запускает фиксированный
preflight и просит AI подготовить release notes, риски и ручной checklist. Итог
сохраняется в `docs/generated/` с unified diff; App Store upload, signing и
archive намеренно остаются ручными шагами. Подробности:
[`DAY_35_RELEASE_READINESS_ASSISTANT.md`](DAY_35_RELEASE_READINESS_ASSISTANT.md).
Сценарий записи: [`DAY_35_RELEASE_READINESS_SCREENCAST.md`](DAY_35_RELEASE_READINESS_SCREENCAST.md).

## Developer Assistant

В macOS-чате появился отдельный режим **Day 31 — Developer Assistant** и
команда `/help <вопрос>`. Оба запускают проектный RAG: Indexing MCP ищет ответ по индексированным
`README.md`, `docs/` и исходникам проекта, а Project MCP добавляет текущую
Git-ветку. Факты об архитектуре подтверждаются проверяемыми RAG-цитатами.

```text
/help Где в macOS-приложении подключаются MCP-серверы?
```

Для демонстрации выберите в поле `Mode` пункт `Day 31 — Developer Assistant`.

Подробности: [`docs/DEVELOPER_ASSISTANT.md`](docs/DEVELOPER_ASSISTANT.md),
схема MCP: [`docs/PROJECT_CONTEXT_API.md`](docs/PROJECT_CONTEXT_API.md),
готовый сценарий: [`DAY_31_DEVELOPER_ASSISTANT_SCREENCAST.md`](DAY_31_DEVELOPER_ASSISTANT_SCREENCAST.md).

Запуск Project MCP:

```bash
cd MCPServer
.venv/bin/uv run aiadvent-project-mcp
```

## День 32 — AI PR Review

В macOS-приложении появился режим **Day 32 — AI PR Review**. На
локально checkout-нутой ветке PR команда `/review` запускает пайплайн:
Project MCP получает branch, changed files и diff относительно `main`, после
чего RAG добавляет индексированные `README.md`, `docs/` и исходный код.
OpenAI-модель возвращает три части ревью: потенциальные баги, архитектурные
проблемы и рекомендации. API key вводится в защищённое поле приложения и не
попадает в репозиторий; GitHub Action для демонстрации не требуется.

Подробности: [`DAY_32_AI_PR_REVIEW.md`](DAY_32_AI_PR_REVIEW.md),
сценарий: [`DAY_32_AI_PR_REVIEW_SCREENCAST.md`](DAY_32_AI_PR_REVIEW_SCREENCAST.md).

---

# AI Advent — RAG и память задачи

В День 25 macOS-приложение стало многоходовым RAG-чатом, который сохраняет историю, обновляет память текущей задачи и продолжает отвечать по найденным документам с обязательными источниками.

```text
новое сообщение
→ история диалога + сохранённая память задачи
→ обновление цели, уточнений, ограничений и терминов
→ самостоятельный поисковый запрос
→ поиск 12 фрагментов
→ порог 0,40 и повторная сортировка
→ 4 итоговых фрагмента
→ ответ с проверенными источниками и цитатами
→ сохранение сообщения и обновлённой памяти в SQLite
```

## Что добавлено

- новый режим `Memory RAG Chat`;
- постоянная история пользовательских и ответных сообщений;
- автоматическая память задачи для каждой ветки диалога;
- учёт памяти при формировании поискового запроса;
- учёт цели и ограничений при генерации ответа;
- обязательные источники, `section`, `chunk_id` и дословные цитаты;
- отдельная очистка памяти задачи;
- копирование памяти при создании веток;
- автоматическая проверка двух сценариев по 10 сообщений.

## Режимы агента

- `Without RAG` — прямой запрос к OpenAI;
- `Basic RAG` — обычный поиск четырёх ближайших фрагментов;
- `Enhanced RAG` — переформулирование, фильтрация и повторная сортировка;
- `Grounded RAG` — проверенные источники и цитаты;
- `Memory RAG Chat` — проверенный RAG плюс история и память задачи.

Режимы предыдущих дней сохранены для отдельных демонстраций.

## Память задачи

После каждого сообщения в режиме `Memory RAG Chat` обновляются четыре части состояния:

```text
Goal            — цель диалога
Clarifications  — что пользователь уже уточнил
Constraints     — активные ограничения
Terms           — зафиксированные обозначения и их значения
```

Пример:

```text
Goal:
Выбрать способ разбиения документов для проектного RAG

Clarifications:
- точность важнее задержки
- приоритет — поиск функций и типов

Constraints:
- использовать только локальную базу
- передавать не больше четырёх чанков
- не менять embeddinggemma

Terms:
- F = fixed-size
- S = structure-aware
```

Состояние является полным текущим снимком, а не списком последних изменений. Модель должна сохранять ранее подтверждённые сведения, пока пользователь явно их не изменит.

## Один подготовительный запрос вместо двух

Перед поиском OpenAI возвращает структурированный результат:

```json
{
  "search_query": "самостоятельный запрос для поиска",
  "goal": "текущая цель",
  "clarifications": ["уточнение"],
  "constraints": ["ограничение"],
  "terms": [
    { "term": "F", "meaning": "fixed-size strategy" }
  ]
}
```

Один вызов одновременно:

1. разрешает ссылки вроде «а какие значения у них?»;
2. обновляет память задачи;
3. формирует самостоятельный запрос для локального поиска.

Это сокращает количество сетевых вызовов на каждом ходе.

## История диалога

Сообщения сохраняются в таблице `chat_messages` с `branchID`. После перезапуска приложения выбранная ветка загружается из SQLite.

Для очередного ответа используются:

- последние сообщения текущей ветки;
- постоянная память задачи;
- новый вопрос;
- найденные чанки.

История и память помогают понять намерение пользователя, но не считаются доказательством фактов. Фактические утверждения подтверждаются только найденными чанками.

## Хранение памяти

Добавлена таблица:

```text
conversation_task_memory
├── branchID
├── goal
├── clarificationsJSON
├── constraintsJSON
├── termsJSON
├── revision
├── createdAt
└── updatedAt
```

Для каждой ветки хранится отдельное состояние. При создании ответвлений память копируется вместе с историей, после чего ветки могут развиваться независимо.

Кнопка `Clear` удаляет историю и всю память задач. Кнопка `Reset task memory` очищает только состояние активной ветки, не удаляя сообщения.

## Формирование ответа

`Memory RAG Chat` использует строгий контракт Дня 24:

```text
Ответ
... подтверждённый факт [S1]

Источники
- [S1] source — section, chunk_id

Цитаты
> [S1] дословный фрагмент найденного чанка
```

Приложение проверяет:

- номер источника существует среди найденных фрагментов;
- цитата дословно входит в указанный чанк;
- номера в ответе совпадают со списком доказательств;
- путь, раздел и `chunk_id` взяты из результата поиска.

Если контекст не проходит установленный порог, агент отвечает «Не знаю» и просит уточнить вопрос.

## Интерфейс macOS

В левой панели выбрать:

```text
Memory RAG Chat
Fixed-size
Candidates before: 12
Top-K after: 4
Similarity ≥ 0.40
```

После первого сообщения прокрутить левую панель вниз. Появятся:

- `Last Retrieval` — найденные и отфильтрованные фрагменты;
- `Grounding Check` — результат проверки источников и цитат;
- `Task Memory` — цель, уточнения, ограничения, термины и номер обновления.

У `Last Retrieval` нет отдельной кнопки: он появляется после RAG-запроса.

## Два длинных сценария

Кнопка `Open memory chat check` открывает окно `Memory RAG Scenarios`.

Окно запускает два изолированных диалога по 10 сообщений:

1. выбор способа разбиения документов;
2. объяснение архитектуры MCP.

Каждый из 20 ходов выполняет настоящий цикл:

```text
обновление памяти → локальный поиск → проверенный ответ
```

Для каждого сценария фиксируются:

- ответы с источниками — ожидается `10/10`;
- ответы с цитатами — ожидается `10/10`;
- номер обновления памяти — ожидается `10/10`;
- сохранение контрольных терминов и ограничений;
- отсутствие неожиданных отказов.

Проверка выполняет много запросов и может занять несколько минут. Для скринкаста её лучше запустить заранее. Результат сохраняется через `Export Markdown`.

## Запуск

### Ollama

```bash
brew services start ollama
ollama pull embeddinggemma
```

### Day 26 — Local LLM

`embeddinggemma` используется только для embeddings в RAG. Для локального
чата установите отдельную генеративную модель:

```bash
ollama pull qwen3:8b
ollama run qwen3:8b "Привет"
```

В приложении выберите режим `Day 26 — Local LLM`, укажите `qwen3:8b` и нажмите
`Check Ollama`. Обычный чат отправляется на `http://127.0.0.1:11434/v1/chat/completions`
и не требует OpenAI API key. Режим OpenAI и embedding/RAG-настройки остаются
независимыми.

### Day 28 — Ollama + RAG

Выберите в macOS sidebar `Day 28 — Ollama + RAG`. Retrieval всегда остаётся
локальным: Indexing MCP на `:8003` создаёт query embedding через
`embeddinggemma` и ищет chunks в SQLite-индексе Недели 6. В качестве генератора
можно выбрать Ollama (`qwen3:8b`, полностью локально) или OpenAI (локальный
retrieval + облачная генерация). Для Ollama API key не нужен.

Перед запуском Day 28 должны работать оба сервиса:

```bash
brew services start ollama
cd MCPServer
.venv/bin/uv run aiadvent-indexing-mcp
```

Нажмите `Check local RAG`, чтобы проверить Ollama, completed index и Indexing
MCP. Демонстрационные сценарии: `DAY_28_OLLAMA_RAG_TEST_CASES.md`.

### День 29 — Optimized Local LLM

В режиме `Day 29 — Optimized Local LLM` используется локальный профиль
`day29-qwen3-rag`, созданный из текущей квантованной `qwen3:8b` (`Q4_K_M`).
Профиль задаёт `temperature 0.1`, context `8192`, максимум `384` токена,
фиксированный seed и prompt-шаблон для citation-grounded RAG. Это runtime-
оптимизация, а не повторное квантование уже квантованного Q4-файла.

```bash
ollama create day29-qwen3-rag -f Modelfile.day29-q4
ollama show day29-qwen3-rag
ollama ps
```

Сравнение baseline и optimized профиля описано в
`DAY_29_LOCAL_LLM_TEST_CASES.md`.

### День 30 — Private local LLM service

`PrivateLLMService` — отдельный FastAPI-сервис перед localhost Ollama. Он
отдаёт простой web chat и OpenAI-compatible `POST /v1/chat/completions`, но
требует API key, ограничивает payload/output, rate limit и число одновременных
генераций. На Mac сервис и Ollama слушают только `127.0.0.1`; для iPhone
используется private HTTPS через Tailscale Serve, а не публичный Funnel.

```bash
cd PrivateLLMService
cp .env.example .env
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e .
set -a; source .env; set +a
uvicorn app.main:app --host 127.0.0.1 --port 8088
```

После входа в Tailscale на Mac и iPhone:

```bash
tailscale serve --https=443 http://127.0.0.1:8088
tailscale serve status
```

Полная настройка, команды остановки, API пример и VPS-вариант — в
[PrivateLLMService/README.md](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/PrivateLLMService/README.md). Проверки для презентации:
`DAY_30_PRIVATE_SERVICE_TEST_CASES.md`.

### Четыре MCP-сервера

В четырёх вкладках Terminal:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

```bash
.venv/bin/uv run aiadvent-research-mcp
.venv/bin/uv run aiadvent-documents-mcp
.venv/bin/uv run aiadvent-workspace-mcp
.venv/bin/uv run aiadvent-indexing-mcp
```

### Приложение

```bash
open /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent.xcodeproj
```

Выбрать схему `AIAdventMac`, модель `Simple` и ввести OpenAI API key.

## Быстрая демонстрация

1. Выбрать `Memory RAG Chat` и настройки `12 / 4 / 0.40`.
2. Нажать `Clear`, затем при необходимости `Reset task memory`.
3. Начать цель: «Хочу подготовить объяснение архитектуры MCP в macOS-клиенте».
4. Уточнить: «Нужно показать все четыре сервера».
5. Зафиксировать термин: «Сервер инструмента называем владельцем».
6. Задать вопрос с местоимением: «А как он связан с полным именем инструмента?».
7. Показать, что поисковый запрос стал самостоятельным, а `Task Memory` сохранила цель и термин.
8. Показать источники в каждом ответе.
9. Открыть `Open memory chat check` и показать итог двух сценариев.

Полный сценарий: [MEMORY_RAG_SCREENCAST.md](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MEMORY_RAG_SCREENCAST.md).

## Проверки

Детерминированная проверка двух сценариев по 10 ходов:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/App/RAGModels.swift \
  AIAdvent/App/GroundedRAG.swift \
  AIAdvent/App/ConversationTaskMemory.swift \
  MCPServer/tests/ConversationTaskMemorySmoke.swift \
  -o /tmp/aiadvent-memory-chat-smoke
/tmp/aiadvent-memory-chat-smoke
```

Полная регрессия:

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

Все тест-кейсы: [MEMORY_RAG_TEST_CASES.md](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MEMORY_RAG_TEST_CASES.md).

## Основные файлы

```text
AIAdvent/App/ConversationTaskMemory.swift
AIAdvent/App/ConversationTaskMemoryRepository.swift
AIAdvent/App/ConversationTaskMemoryUpdater.swift
AIAdvent/App/GroundedRAGAnswerGenerator.swift
AIAdvent/App/Agent.swift
AIAdvent/Mac/MemoryChatEvaluationView.swift
MCPServer/tests/ConversationTaskMemorySmoke.swift
```
