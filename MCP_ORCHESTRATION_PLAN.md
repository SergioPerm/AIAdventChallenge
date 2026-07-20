# План: orchestration нескольких MCP-серверов

## Статус реализации

Реализовано 28 июня 2026 года:

- три независимых FastMCP endpoint и семь native tools;
- Swift registry/router с qualified tool names;
- восемь model-driven tool-раундов;
- execution trace в console и macOS sidebar;
- deterministic Swift router smoke test;
- 25 Python tests;
- реальный HTTP flow из шести вызовов через три сервера;
- успешные macOS и iOS Simulator builds.

Ручная проверка выбора tools реальной OpenAI-моделью требует пользовательского API key.

## Цель

Расширить AIAdventMac так, чтобы один агент работал сразу с несколькими независимыми MCP-серверами:

- получал инструменты каждого зарегистрированного сервера;
- передавал модели единый каталог инструментов;
- маршрутизировал выбранный моделью инструмент на сервер-владелец;
- возвращал результат модели и продолжал цикл;
- выполнял длинный зависимый flow без жёстко заданной последовательности.

Оркестратором остаётся OpenAI-модель и существующий agent loop. MCP-серверы не вызывают друг друга и не знают о полном пользовательском сценарии.

## Основной принцип

```text
Пользователь
    ↓
OpenAI-модель — выбирает следующий tool
    ↓
MultiMCPToolService — определяет сервер-владелец
    ├── Research MCP
    ├── Documents MCP
    └── Workspace MCP
    ↓
Результат tool возвращается модели
    ↓
Следующий tool или финальный ответ
```

В Swift нельзя добавлять бизнес-условия вида:

```text
после search всегда вызвать compare
после compare всегда вызвать save_markdown
```

Порядок определяется пользовательским намерением, описаниями инструментов и результатами предыдущих вызовов.

## Демонстрационные MCP-серверы

### 1. Research MCP

Endpoint:

```text
http://127.0.0.1:8000/mcp
```

Инструменты:

- `search` — поиск материалов в Wikipedia;
- в первой версии используется уже реализованный Wikipedia client.

### 2. Documents MCP

Endpoint:

```text
http://127.0.0.1:8001/mcp
```

Инструменты:

- `summarize` — краткая структурированная выжимка одного результата;
- `compare` — сравнение двух или нескольких наборов материалов;
- `render_report` — преобразование анализа в итоговый Markdown-отчёт.

Инструменты остаются детерминированными и не используют второй OpenAI API key.

### 3. Workspace MCP

Endpoint:

```text
http://127.0.0.1:8002/mcp
```

Инструменты:

- `save_markdown` — безопасное сохранение Markdown внутри разрешённой директории;
- `read_file` — чтение ранее сохранённого файла из разрешённой директории;
- `verify_file` — проверка существования, размера и SHA-256 файла.

Абсолютные пользовательские пути и directory traversal запрещены. Существующие файлы не перезаписываются молча.

## Регистрация серверов в macOS-приложении

Первая версия использует статическую конфигурацию в composition root приложения. Редактирование списка серверов через UI не входит в задачу.

Предлагаемая модель:

```swift
struct MCPServerConfiguration: Sendable {
    let id: String
    let title: String
    let endpoint: URL
}
```

Регистрация:

```swift
let servers = [
    MCPServerConfiguration(
        id: "research",
        title: "Research MCP",
        endpoint: URL(string: "http://127.0.0.1:8000/mcp")!
    ),
    MCPServerConfiguration(
        id: "documents",
        title: "Documents MCP",
        endpoint: URL(string: "http://127.0.0.1:8001/mcp")!
    ),
    MCPServerConfiguration(
        id: "workspace",
        title: "Workspace MCP",
        endpoint: URL(string: "http://127.0.0.1:8002/mcp")!
    )
]
```

Для каждого endpoint создаётся отдельный MCP client и отдельная сессия.

## Имена инструментов и маршрутизация

Нативные имена MCP tools могут совпадать на разных серверах. Поэтому модель получает qualified name:

```text
<server-id>__<native-tool-name>
```

Примеры:

```text
research__search
documents__summarize
documents__compare
documents__render_report
workspace__save_markdown
workspace__read_file
workspace__verify_file
```

Двойное подчёркивание совместимо с ограничениями имён OpenAI function tools и однозначно отделяет server ID от native tool name.

Внутренний route хранится отдельно от схемы, которую видит модель:

```swift
struct MCPToolRoute: Sendable {
    let serverID: String
    let nativeToolName: String
}
```

После `tools/list` сервис строит таблицу:

```text
research__search       → research / search
documents__compare     → documents / compare
workspace__verify_file → workspace / verify_file
```

При `callTool(name:argumentsJSON:)` сервис:

1. находит qualified name в route table;
2. выбирает MCP client по `serverID`;
3. вызывает native tool name без namespace;
4. возвращает результат agent loop без изменения.

Endpoint и детали маршрутизации модели не передаются.

## Изменения Swift

### `MCPToolService.swift`

- добавить конфигурацию зарегистрированного сервера;
- добавить внутреннюю модель route;
- при необходимости дополнить ошибки duplicate server ID, duplicate qualified tool и unknown route.

### `MCPClientService.swift`

- сохранить один низкоуровневый `SwiftMCPClientService` на один endpoint;
- убрать ориентированные на единственный endpoint сообщения об ошибках;
- добавить `MultiMCPToolService`, который агрегирует tools и маршрутизирует calls;
- отключение должно закрывать соединения со всеми серверами.

### `AIAdventMacApp.swift`

- зарегистрировать три конфигурации;
- передать в `Agent` один `MultiMCPToolService` вместо single-server клиента.

### `Agent.swift`

- сохранить `tool_choice: auto`;
- сохранить `parallel_tool_calls: false`, поскольку этапы flow зависят от результатов предыдущих этапов;
- увеличить лимит с 3 до 8 tool-раундов;
- не добавлять проверки конкретных имён или серверов;
- сделать ошибки подключения server-aware.

Восемь tool-раундов означают до восьми последовательных вызовов tools и ещё один запрос к модели для финального текстового ответа.

### Наблюдаемость

Добавить execution trace для каждого вызова:

```swift
struct MCPToolExecutionEvent: Sendable {
    let round: Int
    let qualifiedToolName: String
    let serverID: String
    let nativeToolName: String
    let status: Status
    let duration: Duration
}
```

Минимально trace должен выводиться в console. Предпочтительно также показывать последний flow в macOS UI, чтобы выбор и порядок инструментов можно было проверить без чтения Python-логов.

Аргументы и результаты нельзя безусловно логировать целиком: они могут быть большими или содержать пользовательские данные.

## Изменения Python

Внутри существующего `MCPServer/` создать три независимых server entry points. Каждый entry point запускает собственный FastMCP app на отдельном порту.

Предлагаемая структура:

```text
MCPServer/src/
├── research_mcp_server/
│   ├── __init__.py
│   ├── search_client.py
│   └── server.py
├── documents_mcp_server/
│   ├── __init__.py
│   ├── analyzer.py
│   └── server.py
└── workspace_mcp_server/
    ├── __init__.py
    ├── file_store.py
    └── server.py
```

Предлагаемые scripts в `pyproject.toml`:

```text
aiadvent-research-mcp
aiadvent-documents-mcp
aiadvent-workspace-mcp
```

Можно переиспользовать текущие `search_client.py`, `summarizer.py` и `file_store.py`, переместив их в соответствующие пакеты. Общей бизнес-цепочки между Python-пакетами быть не должно.

## Полный пример использования

Ниже показан реализованный сценарий. Все указанные server entry points доступны после `uv sync`.

### Запуск серверов

Открыть три Terminal-сессии.

Research MCP:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-research-mcp
```

Documents MCP:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-documents-mcp
```

Workspace MCP:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-workspace-mcp
```

Затем запустить схему `AIAdventMac`, указать OpenAI API key и включить MCP.

### Пользовательский запрос

```text
Найди в Wikipedia информацию о Structured Concurrency в Swift и Kotlin.
Сравни подходы, подготовь Markdown-отчёт, сохрани его как
structured-concurrency-comparison.md и проверь сохранённый файл.
```

### Ожидаемый model-driven flow

```text
1. research__search
   query: "Swift Structured Concurrency"

2. research__search
   query: "Kotlin Structured Concurrency"

3. documents__compare
   content: результаты обоих search-вызовов

4. documents__render_report
   content: результат compare

5. workspace__save_markdown
   content: Markdown из render_report
   filename: "structured-concurrency-comparison.md"

6. workspace__verify_file
   filename: имя, фактически возвращённое save_markdown

7. финальный ответ модели
   содержит краткий итог, путь, размер и SHA-256
```

Swift не должен заранее знать этот порядок. После каждого tool result модель сама выбирает следующий вызов.

Фактическое имя сохранённого файла может получить числовой suffix, поэтому `verify_file` должен использовать результат `save_markdown`, а не исходное предположение модели.

## Дополнительные сценарии выбора tools

### Только один сервер

Запрос:

```text
Найди в Wikipedia информацию об actor model.
```

Ожидается:

```text
research__search → финальный ответ
```

Documents и Workspace MCP не вызываются.

### Два сервера без сохранения

Запрос:

```text
Найди информацию о Swift actors и сделай краткую выжимку. Файл не создавай.
```

Ожидается:

```text
research__search → documents__summarize → финальный ответ
```

Ни один инструмент Workspace MCP не вызывается.

### Прямое сохранение без исследования

Запрос:

```text
Сохрани следующий Markdown как meeting-note.md: # Meeting\n\nRelease on Friday.
```

Ожидается:

```text
workspace__save_markdown → финальный ответ
```

Research и Documents MCP не вызываются.

### Сохранение с проверкой

Запрос:

```text
Сохрани этот Markdown как note.md и затем проверь, что файл записан корректно.
```

Ожидается:

```text
workspace__save_markdown → workspace__verify_file → финальный ответ
```

## Проверки

### Unit tests: registry и router

- инструменты собираются со всех зарегистрированных серверов;
- native tool names преобразуются в qualified names;
- исходные description и input schema сохраняются;
- одинаковые native names разных серверов не конфликтуют;
- qualified name маршрутизируется только на правильный client;
- в MCP call передаётся native name, а не qualified name;
- неизвестный qualified name завершается контролируемой ошибкой;
- duplicate server ID и duplicate qualified tool обнаруживаются;
- `disconnect()` вызывается для всех созданных клиентов.

### Unit tests: agent loop

Использовать scripted fake model responses и fake MCP clients. Зафиксировать полный сценарий:

```text
research/search
research/search
documents/compare
documents/render_report
workspace/save_markdown
workspace/verify_file
final response
```

Проверить:

- точный порядок;
- точного server owner для каждого вызова;
- перенос реального результата предыдущего tool в следующий вызов;
- сохранение `tool_call_id`;
- остановку после финального ответа;
- ошибку после превышения лимита;
- отсутствие `save_markdown`, когда пользователь не просил сохранять.

### Python tests

- точный набор tools каждого сервера;
- сервер не экспортирует инструменты соседнего сервера;
- существующие проверки Wikipedia parsing и ошибок сети;
- summarization, comparison и Markdown rendering;
- защита file paths и collision-safe filenames;
- чтение и verification только внутри workspace output;
- byte count и SHA-256.

### Реальный HTTP smoke test

1. запустить три процесса;
2. выполнить `initialize` и `tools/list` для каждого endpoint;
3. проверить уникальные наборы tools;
4. вручную выполнить cross-server flow с переносом результатов;
5. проверить созданный файл и SHA-256;
6. удалить smoke-test файл.

### Ручная проверка модельной оркестрации

В AIAdventMac выполнить полный пример и негативные сценарии. Сопоставить execution trace с ожидаемыми ограничениями порядка.

Для реальной модели допустима семантически эквивалентная последовательность, если:

- использованы правильные серверы;
- зависимый tool не вызван до получения его входных данных;
- запись выполняется только по явной просьбе;
- verification использует фактический результат сохранения;
- финальный ответ появляется только после завершения требуемых операций.

## Политика ошибок первой версии

- если `tools/list` недоступен хотя бы для одного включённого сервера, запрос завершается понятной ошибкой с названием сервера и endpoint;
- частичная тихая деградация не используется, чтобы модель не получила неожиданно неполный каталог tools;
- ошибка одного tool не перенаправляется автоматически на одноимённый tool другого сервера;
- неизвестный route отклоняется до сетевого вызова;
- ошибки MCP tools возвращаются с server ID и native tool name.

## Acceptance criteria

- зарегистрированы минимум три независимых MCP endpoint;
- модель получает объединённый каталог qualified tools;
- каждый tool call маршрутизируется на сервер-владелец;
- модель, а не Swift-код, выбирает tools и их порядок;
- работает flow минимум из шести последовательных tool calls через три сервера;
- execution trace показывает server, tool, round, status и порядок;
- сценарии с одним сервером и подмножеством серверов не вызывают лишние tools;
- deterministic tests подтверждают точный cross-server порядок;
- реальный HTTP smoke test и macOS build завершаются успешно;
- README содержит команды запуска всех серверов и примеры запросов.

## Не входит в задачу

- MCP-сервер, который сам выступает клиентом других MCP-серверов;
- жёстко заданный workflow engine;
- параллельные tool calls;
- динамическое добавление endpoints через UI;
- удалённые MCP-серверы, OAuth и управление секретами;
- автоматический fallback между серверами.

## Порядок реализации

1. Зафиксировать server/tool contracts и qualified naming.
2. Разделить текущий Python MCP package на три server entry points.
3. Добавить Swift registry и `MultiMCPToolService`.
4. Подключить registry в macOS composition root.
5. Увеличить лимит agent loop и добавить execution trace.
6. Добавить unit tests для routing и scripted long flow.
7. Выполнить Python tests, builds и HTTP smoke test.
8. Выполнить ручную проверку model-driven orchestration.
9. Обновить README и implementation context фактическими результатами.
