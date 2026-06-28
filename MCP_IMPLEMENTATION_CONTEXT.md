# Handoff: MCP Research Notes Pipeline

> Этот документ фиксирует предыдущую одно-серверную реализацию. Актуальная multi-server orchestration реализована по `MCP_ORCHESTRATION_PLAN.md`; команды запуска и проверок находятся в `MCPServer/README.md`. После smoke test все три сервера остановлены, порты 8000–8002 свободны.

Актуально на 28 июня 2026 года.

## Текущая задача

В AIAdvent реализован один MCP-сервер с тремя независимыми инструментами:

```text
search → summarize → save_to_file
```

Последовательность не зашита в Swift или Python. OpenAI-модель выбирает один tool, несколько tools или полную цепочку по смыслу пользовательского запроса.

Старая фича Hacker News Tech Radar полностью удалена:

- нет APScheduler и фонового polling;
- нет SQLite и snapshots/digests;
- нет Hacker News client;
- нет Tech Radar tools;
- нет автоматических сводок, notification и специального sidebar UI.

## Что реализовано

### `search`

Ищет статьи через публичный Wikipedia Action API без API-ключа.

Аргументы:

- `query`, обязательный, 1–200 символов;
- `limit`, 1–10, по умолчанию 5;
- `language`, Wikipedia language code, по умолчанию `en`.

Возвращает JSON с исходным query, языком, количеством результатов и массивом `title` / `extract` / `url`.

### `summarize`

Принимает обычный текст либо полный JSON из `search` и создаёт детерминированную extractive-выжимку.

Аргументы:

- `content`, обязательный;
- `max_points`, 1–10, по умолчанию 5;
- `title`, необязательный заголовок для plain text.

Возвращает:

- title;
- overview;
- key points;
- sources;
- готовый Markdown.

В Python-сервере нет второго OpenAI API key. Инструмент очищает текст, выделяет уникальные информативные предложения и сохраняет ссылки на источники.

### `save_to_file`

Принимает Markdown и необязательное имя файла. Запись разрешена только внутри `MCPServer/output/`.

Защита:

- абсолютные пути и directory traversal запрещены;
- имя нормализуется;
- `.md` добавляется автоматически;
- существующий файл не перезаписывается, используется числовой suffix;
- ответ содержит абсолютный путь, размер и SHA-256.

`output/` исключён из Git.

## Автоматическая оркестрация

Универсальный agent loop в `Agent.swift` сохранён:

1. Swift получает `tools/list` от MCP.
2. Передаёт schemas модели с `tool_choice: auto`.
3. `parallel_tool_calls` выключен.
4. Выполняет tool, выбранный моделью.
5. Возвращает результат модели как `role=tool`.
6. Модель может вызвать следующий tool или сразу ответить пользователю.

Лимит в три tool-раунда позволяет выполнить полную цепочку `search → summarize → save_to_file`, после чего модель формирует финальный ответ.

Описания tools требуют:

- искать только при необходимости внешних данных;
- summarization выполнять только по запросу пользователя;
- сохранять файл только при явной просьбе;
- передавать реальный результат предыдущего этапа в следующий.

## Структура Python

```text
MCPServer/src/research_pipeline_mcp_server/
├── __init__.py
├── file_store.py
├── models.py
├── search_client.py
├── server.py
└── summarizer.py
```

Package:

```text
aiadvent-research-pipeline-mcp
```

Команда:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv sync --extra dev
.venv/bin/uv run aiadvent-research-pipeline-mcp
```

Endpoint:

```text
http://127.0.0.1:8000/mcp
```

На момент handoff MCP-сервер остановлен:

```text
нет активного процесса
порт 8000 свободен
```

Перед ручным тестированием сервер нужно запустить командой выше.

## Swift/macOS

Сохранены универсальные компоненты:

- `AIAdvent/Mac/MCPClientService.swift`;
- `AIAdvent/App/MCPToolService.swift`;
- agent tool loop;
- sidebar toggle `Use custom MCP server`;
- MCP endpoint.

Удалены:

- `generateScheduledTechDigest`;
- Tech Radar metadata/delivery models;
- 15-минутный polling;
- UserDefaults digest ID;
- notification authorization/delivery;
- Tech Radar UI controls.

Новый pipeline работает через обычный чат и не требует отдельного экрана.

## Проверки

Python tests:

```text
17 passed
```

Покрыты:

- Wikipedia parsing и ordering;
- empty results, HTTP errors, malformed response;
- summary из search JSON и plain text;
- дедупликация предложений и источников;
- path traversal;
- collision-safe filenames;
- byte count и SHA-256;
- точный набор MCP tools;
- полный перенос search result → summary → saved file.

macOS build:

```text
AIAdventMac: BUILD SUCCEEDED
```

iOS Simulator build:

```text
AIAdvent: BUILD SUCCEEDED
```

Реальный MCP HTTP smoke test:

- initialize: успешно;
- tools/list: `search`, `summarize`, `save_to_file`;
- реальный Wikipedia search: 2 результата;
- summarize: 4 key points;
- save_to_file: файл записан;
- содержимое, source URL и SHA-256 проверены;
- terminal logs явно показывают `search → summarize → save_to_file`;
- тестовый файл после проверки удалён.

## Оставшаяся ручная проверка

Нужен пользовательский OpenAI API key, поэтому модельный выбор tools проверяется вручную в `AIAdventMac`.

Основной запрос:

```text
Найди в Wikipedia информацию о Swift Concurrency, сделай краткую выжимку и сохрани её в swift-concurrency.md.
```

Ожидается:

```text
search → summarize → save_to_file → финальный ответ
```

Также проверить запрос без сохранения: `save_to_file` не должен вызываться.

Подробный план и acceptance criteria находятся в `MCP_RESEARCH_PIPELINE_PLAN.md`. Команды и примеры — в `MCPServer/README.md`.

## Ограничения

- `summarize` extractive: он не переводит исходный текст сам по себе;
- для русскоязычного результата следует искать с `language: ru` либо попросить модель изложить финальный ответ по-русски;
- Wikipedia подходит для демонстрации orchestration, но не является универсальным web search;
- сервер запускается вручную и должен работать одновременно с macOS-приложением.
