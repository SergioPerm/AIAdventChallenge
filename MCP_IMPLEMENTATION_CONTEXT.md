# MCP implementation context: Tech Radar

Актуально на 28 июня 2026 года.

## Задача

Реализовать MCP-инструмент с периодическим выполнением, который:

- регулярно собирает внешние данные;
- сохраняет историю в SQLite;
- выполняется независимо от пользовательского tool call;
- возвращает агрегированный результат;
- позволяет существующему AIAdvent Agent формировать регулярную сводку.

Выбранный сценарий: персональный Hacker News Tech Radar по темам Swift, iOS, Apple, AI agents и MCP.

Предыдущий GitHub MCP-инструмент полностью удалён. Сервер не использует GitHub API и не требует `GITHUB_TOKEN`.

## Итоговая архитектура

```text
Hacker News API
    -> APScheduler collection job
    -> SQLite stories + snapshots + runs
    -> deterministic digest aggregator
    -> FastMCP tools
    -> Swift MCP client
    -> AIAdvent Agent
    -> chat summary + optional macOS notification
```

## Python MCP-сервер

Каталог: `MCPServer/`.

Package и команда запуска:

```text
tech_radar_mcp_server
aiadvent-tech-radar-mcp
```

Endpoint не изменился:

```text
http://127.0.0.1:8000/mcp
```

Транспорт:

- stateless Streamable HTTP;
- JSON responses;
- Uvicorn;
- один worker/process.

### Основные файлы

```text
MCPServer/src/tech_radar_mcp_server/
├── aggregator.py
├── database.py
├── hacker_news_client.py
├── matcher.py
├── models.py
├── server.py
└── service.py
```

### Зависимости

- `mcp[cli]>=1.27,<2`;
- `httpx>=0.28,<1`;
- `apscheduler>=3.11,<4`;
- `uvicorn>=0.34,<1`;
- `python-dotenv>=1.0,<2`.

SQLite используется через стандартный Python `sqlite3`.

## Внешний источник

Официальный Hacker News Firebase API:

```text
GET /v0/topstories.json
GET /v0/newstories.json
GET /v0/item/{id}.json
```

Токен не требуется.

Клиент поддерживает:

- timeout;
- ограничение конкурентных item requests;
- короткие retries для transport errors, `429` и `5xx`;
- invalid JSON;
- `null` item;
- missing fields;
- deleted/dead stories;
- частичный batch result, если отдельные items не загрузились.

## Расписание

APScheduler jobs:

| ID | По умолчанию | Назначение |
|---|---:|---|
| `tech-radar-collect` | каждые 15 минут | сбор top/new stories и snapshots |
| `tech-radar-build-digest` | каждые 6 часов | сохранение агрегированного digest |
| `tech-radar-cleanup` | ежедневно 03:30 UTC | retention cleanup |

Настройки:

- `max_instances=1`;
- `coalesce=True`;
- `misfire_grace_time`;
- UTC;
- concurrent manual/scheduled calls используют один in-flight collection task;
- manual collection принудительно обновляет уже совпавшие stories для демонстрации динамики.

### Важный lifecycle нюанс

Внутренний FastMCP lifespan не используется для scheduler. При `stateless_http=True` этот lifespan может создаваться для отдельных MCP-запросов, из-за чего background service стартовал бы и останавливался вместе с request/session.

Реализация использует внешний Starlette/Uvicorn application lifespan:

1. создаёт SQLite и сервис;
2. запускает единственный APScheduler;
3. держит `mcp.session_manager.run()`;
4. при остановке завершает scheduler, текущий collection и HTTP client.

Таким образом scheduler живёт ровно столько же, сколько процесс сервера, а не MCP-запрос.

## SQLite

Путь по умолчанию:

```text
MCPServer/data/tech_radar.sqlite3
```

`data/` исключён из Git.

Таблицы:

- `schema_version`;
- `radar_config`;
- `stories`;
- `story_snapshots`;
- `collection_runs`;
- `digests`.

Режимы:

```sql
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
PRAGMA busy_timeout = 5000;
```

В SQLite сохраняются topics и интервалы, поэтому конфигурация переживает restart. Environment variables используются только для создания первой конфигурации новой базы.

Retention:

- старые unmatched stories без snapshots: 7 дней;
- snapshots: 30 дней;
- collection runs: 90 дней;
- digests: 180 дней.

## Topic matching

Поиск выполняется по title:

- lowercase и нормализация пробелов;
- одиночные слова сравниваются по word boundaries;
- фразы сравниваются как нормализованные подстроки;
- одна story может совпадать с несколькими topics;
- deleted/dead stories не попадают в digest.

Значения по умолчанию:

```text
swift
swiftui
ios
xcode
apple developer
mcp
model context protocol
ai agent
llm
```

## Агрегация

Для каждой story берутся первый и последний snapshots окна:

```text
score_delta = last_score - first_score
comments_delta = last_comments - first_comments
score_velocity = score_delta / observed_hours
comment_velocity = comments_delta / observed_hours
momentum = score_delta + 2 * comments_delta
```

Digest возвращает:

- matched/new story totals;
- число snapshots;
- breakdown по topics;
- fastest rising stories;
- most discussed stories;
- top domains;
- source/HN links;
- freshness;
- warnings.

Статусы:

- `ready`;
- `warming_up`;
- `empty`;
- `stale`;
- `unavailable`.

При одном snapshot delta остаётся `null`; сервер не придумывает нулевую динамику.

`digest_id` детерминирован для текущего набора релевантных stories, их score/comments, окна и topics. Пока фактические данные не изменились, ID остаётся тем же, поэтому macOS-клиент не тратит токены и не доставляет одну сводку несколько раз.

## MCP-инструменты

### `configure_tech_radar`

Обязательный параметр:

- `topics: array[string]`.

Опционально:

- `collection_interval_minutes`, 5–1440;
- `digest_interval_hours`, 1–168;
- `digest_window_hours`, 1–168;
- `enabled`.

Инструмент сохраняет конфигурацию, повторно сопоставляет сохранённые titles и обновляет jobs без restart.

### `get_tech_digest`

Опционально:

- `window_hours`, 1–168;
- `topics`;
- `limit`, 1–30;
- `prefer_cached`.

Возвращает агрегат из SQLite. Обычный digest call не маскирует отсутствие scheduler прямым чтением Hacker News.

### `get_tech_radar_status`

Возвращает:

- active config;
- next collection/digest times;
- last collection run;
- story/snapshot/digest counts;
- DB path;
- stale flag и last error.

### `run_tech_collection_now`

Development/demo tool для явного ручного refresh. Может быть исключён из `tools/list` через:

```env
ENABLE_MANUAL_COLLECTION_TOOL=false
```

## Swift/macOS

Существующий `SwiftMCPClientService` остался универсальным: он динамически получает новые tools и schemas, поэтому отдельные жёсткие Swift-модели для Tech Radar не нужны.

Добавлена проактивная доставка:

- sidebar toggle `Automatic Tech Radar summaries`;
- проверка раз в 15 минут, пока приложение запущено;
- ручная кнопка `Check Tech Radar now`;
- direct MCP call `get_tech_digest`;
- summary создаётся моделью только для нового `ready`/`stale` digest;
- системно инициированная сводка сохраняется в chat history без fake user message;
- `digest_id` сохраняется в `UserDefaults` и защищает от дублей;
- после доставки создаётся локальное macOS notification;
- API key остаётся только в существующем UI и не передаётся Python-серверу.

Автоматическая доставка работает только при запущенных macOS app, MCP server и наличии OpenAI API key.

## Настройка

Создать локальный `.env`:

```bash
cd MCPServer
cp .env.example .env
```

Токены не требуются. Настройки по умолчанию уже рабочие.

Запуск:

```bash
cd MCPServer
.venv/bin/uv sync --extra dev
.venv/bin/uv run aiadvent-tech-radar-mcp
```

Или при глобальном `uv`:

```bash
cd MCPServer
uv sync --extra dev
uv run aiadvent-tech-radar-mcp
```

## Проверки

Python:

```text
11 passed
```

Покрыты matcher, HN client, partial batch, SQLite persistence, snapshots, aggregation, stable digest ID, service, reschedule, disable и MCP schemas.

Реальный MCP smoke test на отдельном порту:

- initialize: успешно;
- `tools/list`: только четыре Tech Radar tools;
- startup collection: `succeeded`;
- manual collection: `succeeded`;
- stories: 156;
- snapshots после двух сборов: 10;
- matched stories: 5;
- digest: `ready`;
- fastest rising: 5;
- repeated cached calls: одинаковый `digest_id`;
- scheduler next run возвращается в UTC;
- scheduler стартует один раз на процесс, а не на request.

Swift:

- `AIAdventMac`: `BUILD SUCCEEDED`;
- `AIAdvent` iOS Simulator: `BUILD SUCCEEDED`.

Сборки выполнены через:

```text
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer
```

## Ручной end-to-end шаг

OpenAI API key не выводился и не записывался в репозиторий. Для финальной UI-демонстрации:

1. запустить `uv run aiadvent-tech-radar-mcp`;
2. открыть scheme `AIAdventMac`;
3. ввести OpenAI API key;
4. оставить `Use custom MCP server` включённым;
5. спросить:

   ```text
   Покажи главные темы и самые быстрорастущие обсуждения за последние 24 часа.
   ```

6. для проактивного режима включить `Automatic Tech Radar summaries`.

## Ограничение 24/7

Scheduler работает постоянно, пока жив Python-процесс. На выключенном или спящем Mac сбор невозможен. Для настоящего 24/7 deployment нужен один always-on process и persistent volume для SQLite. Несколько Uvicorn workers с локальным SQLite scheduler не поддерживаются.
