# План: автоматический MCP Research Pipeline

## Цель

Заменить текущую фичу Tech Radar на демонстрационный MCP-пайплайн из нескольких инструментов:

- `search` — получает данные из внешнего источника;
- `summarize` — обрабатывает полученные данные;
- `save_to_file` — сохраняет итог в Markdown-файл.

Все инструменты предоставляет **один MCP-сервер**. Последовательность не должна быть жёстко прописана в Swift-клиенте или Python-сервере: агент самостоятельно выбирает нужные tools и порядок их вызова в зависимости от пользовательского запроса.

## Идея фичи

### Research Notes

Пользователь просит найти информацию по теме, кратко её изложить и при необходимости сохранить как заметку.

Пример полного запроса:

> Найди информацию о Swift Concurrency, сделай краткую выжимку и сохрани её в заметки.

Ожидаемая последовательность, выбранная моделью:

```text
search(query: "Swift Concurrency")
    ↓ search result
summarize(content: search result)
    ↓ summary
save_to_file(content: summary, filename: "swift-concurrency.md")
    ↓ saved file metadata
ответ пользователю
```

Инструменты должны оставаться независимыми:

| Запрос пользователя | Ожидаемые tools |
|---|---|
| «Найди информацию о Swift Concurrency» | `search` |
| «Сократи этот текст» | `summarize` |
| «Сохрани этот текст в заметки» | `save_to_file` |
| «Найди, сократи и сохрани» | `search → summarize → save_to_file` |

## Источник данных

Для `search` использовать публичный Wikipedia API:

- не требует API-ключа;
- возвращает заголовки, выдержки и ссылки;
- легко подменяется mock-клиентом в тестах;
- подходит для стабильной демонстрации передачи данных между tools.

Предпочтительный endpoint:

```text
https://en.wikipedia.org/w/api.php
```

Поддержать параметр языка, чтобы при необходимости обращаться к русской Wikipedia.

## Контракты MCP-инструментов

### `search`

Назначение: найти внешнюю информацию по запросу пользователя.

Вход:

```json
{
  "query": "Swift Concurrency",
  "limit": 5,
  "language": "en"
}
```

Выход:

```json
{
  "query": "Swift Concurrency",
  "results": [
    {
      "title": "Swift (programming language)",
      "extract": "...",
      "url": "https://..."
    }
  ]
}
```

Ограничения:

- непустой запрос ограниченной длины;
- `limit` от 1 до 10;
- HTTP timeout;
- понятная ошибка при недоступности Wikipedia;
- пустой результат является корректным ответом, а не падением сервера.

### `summarize`

Назначение: преобразовать переданный текст или результаты поиска в компактную структурированную выжимку.

Вход:

```json
{
  "content": "JSON или текст, полученный от search",
  "max_points": 5,
  "language": "ru"
}
```

Выход:

```json
{
  "title": "Swift Concurrency",
  "overview": "Краткое описание темы...",
  "key_points": ["...", "..."],
  "sources": [
    {
      "title": "...",
      "url": "https://..."
    }
  ],
  "markdown": "# Swift Concurrency\n\n..."
}
```

Первая версия использует детерминированную обработку на MCP-сервере: очистку текста, удаление повторов, выбор наиболее информативных предложений и сохранение ссылок на источники. Отдельный OpenAI API key внутри Python-сервера не нужен.

### `save_to_file`

Назначение: сохранить переданный результат только тогда, когда пользователь явно попросил сохранить его.

Вход:

```json
{
  "content": "# Swift Concurrency\n\n...",
  "filename": "swift-concurrency.md"
}
```

Выход:

```json
{
  "filename": "swift-concurrency.md",
  "path": "/absolute/path/to/MCPServer/output/swift-concurrency.md",
  "bytes_written": 1234,
  "sha256": "..."
}
```

Требования безопасности:

- запись разрешена только внутри `MCPServer/output/`;
- запрет абсолютных пользовательских путей и `../`;
- нормализация имени файла;
- расширение `.md` добавляется автоматически;
- существующий файл не перезаписывается молча: имя получает безопасный suffix либо возвращается контролируемая ошибка;
- `output/` добавляется в `.gitignore`.

## Автоматическая оркестрация

Оркестратором остаётся OpenAI-модель в macOS-приложении.

Уже существующий agent loop:

1. получает список MCP tools;
2. отправляет схемы инструментов модели с `tool_choice: auto`;
3. выполняет выбранный моделью tool;
4. добавляет его результат как сообщение с ролью `tool`;
5. повторно обращается к модели;
6. продолжает до обычного текстового ответа.

В Swift нельзя добавлять код вида:

```text
always call search
then always call summarize
then always call save_to_file
```

Выбор должен обеспечиваться намерением пользователя, описаниями tools и результатами предыдущих вызовов.

Для корректного поведения описания инструментов должны явно сообщать модели:

- `search` вызывается, когда нужны внешние данные;
- `summarize` вызывается, когда пользователь просит обработать или сократить данные;
- `save_to_file` вызывается только при явной просьбе сохранить результат;
- результат предыдущего tool необходимо передать в аргумент следующего.

Параллельные tool calls остаются отключёнными, поскольку следующий этап зависит от результата предыдущего.

## Изменения Python MCP-сервера

### Удалить Tech Radar

- scheduler и зависимость APScheduler;
- SQLite database и radar configuration;
- Hacker News client;
- aggregator, matcher, snapshots и digests;
- фоновые collection jobs;
- четыре Tech Radar tools;
- старые Tech Radar tests;
- runtime data `tech_radar.sqlite3`;
- Tech Radar README и environment-настройки.

### Создать новый пакет

Предлагаемая структура:

```text
MCPServer/
├── src/research_pipeline_mcp_server/
│   ├── __init__.py
│   ├── models.py
│   ├── search_client.py
│   ├── summarizer.py
│   ├── file_store.py
│   └── server.py
├── tests/
│   ├── test_search_client.py
│   ├── test_summarizer.py
│   ├── test_file_store.py
│   ├── test_server.py
│   └── test_pipeline.py
├── output/
├── pyproject.toml
└── README.md
```

Обновить package/script name, например:

```text
aiadvent-research-pipeline-mcp
```

Оставить минимальные зависимости:

- `httpx`;
- `mcp[cli]`;
- `uvicorn`;
- `pytest` и `pytest-asyncio` для разработки.

## Изменения macOS-приложения

### Сохранить

- `SwiftMCPClientService`;
- `MCPToolServicing`;
- получение `tools/list`;
- универсальный цикл выполнения tool calls;
- переключатель `Use custom MCP server`;
- endpoint `http://127.0.0.1:8000/mcp`.

### Удалить

- `generateScheduledTechDigest`;
- 15-минутный polling;
- `Automatic Tech Radar summaries`;
- `Check Tech Radar now`;
- Tech Radar status;
- `digest_id` в `UserDefaults`;
- Tech Radar notification;
- специальные Tech Radar prompt-инструкции и модели ответа.

Дополнительный UI для нового пайплайна не обязателен: вся демонстрация выполняется через обычный чат.

## Проверка передачи данных

Нужно проверять не только факт вызова трёх tools, но и содержимое аргументов.

Для тестового результата `search`:

```json
{
  "query": "Swift Concurrency",
  "results": [
    {
      "title": "Swift",
      "extract": "Structured concurrency uses async and await.",
      "url": "https://example.com/swift"
    }
  ]
}
```

проверить, что:

1. аргумент `summarize.content` содержит найденный extract и URL;
2. результат `summarize.markdown` передан в `save_to_file.content`;
3. сохранённый файл содержит summary и ссылку на источник;
4. `sha256` из результата совпадает с фактическим содержимым файла.

## Тест-план

### Python unit tests

- разбор ответа Wikipedia;
- пустая выдача;
- network error и timeout;
- очистка и сокращение текста;
- сохранение источников в summary;
- безопасная генерация filename;
- запрет path traversal;
- корректные `bytes_written` и SHA-256.

### MCP protocol tests

- `tools/list` возвращает ровно `search`, `summarize`, `save_to_file`;
- input schema каждого инструмента соответствует контракту;
- каждый tool можно вызвать независимо;
- полный ручной pipeline сохраняет корректный Markdown.

### Agent orchestration tests

Использовать mock OpenAI responses и spy-реализацию `MCPToolServicing`.

Проверить сценарии:

1. только `search`, затем ответ;
2. только `summarize`, затем ответ;
3. только `save_to_file`, затем ответ;
4. `search → summarize`, затем ответ без сохранения;
5. `search → summarize → save_to_file`, затем ответ;
6. модель не вызывает `save_to_file`, если пользователь не просил сохранить;
7. ошибка одного tool останавливает цепочку и отображается пользователю.

### Ручной end-to-end smoke test

1. Запустить новый MCP-сервер.
2. Проверить `tools/list` через MCP Inspector.
3. Запустить `AIAdventMac`.
4. Ввести OpenAI API key и включить MCP.
5. Отправить:

   > Найди информацию о Swift Concurrency, сделай пять тезисов на русском и сохрани в заметку.

6. Убедиться, что без дополнительных сообщений пользователя выполнены три последовательных tool calls.
7. Проверить финальный ответ агента и созданный файл в `MCPServer/output/`.

## Этапы реализации

1. Удалить Python-компоненты Tech Radar и очистить зависимости.
2. Реализовать модели и `search_client`.
3. Реализовать детерминированный `summarize`.
4. Реализовать безопасный `save_to_file`.
5. Зарегистрировать три tools в FastMCP.
6. Добавить Python unit и protocol tests.
7. Удалить Tech Radar-specific код из macOS UI и ViewModel.
8. Сохранить универсальный agent loop без жёсткой последовательности.
9. Добавить orchestration tests с проверкой аргументов.
10. Обновить README и implementation context.
11. Выполнить Python tests, сборку `AIAdventMac` и end-to-end smoke test.

## Критерии готовности

- сервер предоставляет один MCP endpoint и три независимых tools;
- в коде клиента нет жёстко заданного порядка tools;
- один комбинированный запрос автоматически запускает полную цепочку;
- промежуточные данные корректно передаются между инструментами;
- простые запросы вызывают только необходимые tools;
- файл создаётся только по явной просьбе пользователя;
- сохранение ограничено безопасной output-директорией;
- старые Tech Radar scheduler, database, UI и tools полностью удалены;
- тесты проходят, `AIAdventMac` собирается;
- итоговый Markdown содержит summary и ссылки на использованные источники.
