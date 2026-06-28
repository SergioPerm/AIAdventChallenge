# План: периодический MCP-агент Tech Radar

Актуально на 28 июня 2026 года.

## 1. Идея

Добавить в существующий AIAdvent MCP-сервер персональный технологический радар, который круглосуточно отслеживает Hacker News по темам Swift, iOS, Apple, AI agents и MCP.

Сервер должен:

- периодически получать новые и популярные публикации;
- хранить публикации и историю изменения их показателей в SQLite;
- строить агрегированные сводки за выбранный период;
- отдавать сводки агенту через MCP-инструменты;
- переживать перезапуск без потери конфигурации и собранных данных;
- предоставлять состояние планировщика и последнего запуска.

Рабочее название функции: **AIAdvent Tech Radar**.

## 2. Почему Hacker News

Для новой задачи Hacker News подходит лучше GitHub, потому что здесь важна не одна актуальная запись, а изменение данных во времени:

- публикации появляются постоянно;
- рейтинг и число комментариев меняются;
- можно измерять скорость роста интереса;
- можно выделять повторяющиеся темы и популярные источники;
- официальный API публичный и не требует токена;
- API возвращает простой JSON и подходит для фонового сбора.

Официальная документация:

- [Hacker News API](https://github.com/HackerNews/API)
- [APScheduler user guide](https://apscheduler.readthedocs.io/en/stable/userguide.html)

Используемые endpoint:

```text
GET https://hacker-news.firebaseio.com/v0/topstories.json
GET https://hacker-news.firebaseio.com/v0/newstories.json
GET https://hacker-news.firebaseio.com/v0/item/{id}.json
```

На первом этапе не используются Algolia, Reddit, NewsAPI и scraping HTML-страниц. Чем меньше внешних зависимостей и токенов, тем надёжнее демонстрация расписания.

## 3. Пользовательские сценарии

### 3.1. Получение текущей сводки

Пользователь пишет в AIAdvent:

```text
Что интересного произошло в Swift и AI за последние сутки?
```

Модель вызывает `get_tech_digest`, получает агрегированный JSON из локальной базы и формирует человекочитаемый ответ.

### 3.2. Настройка радара

Пользователь пишет:

```text
Отслеживай Swift, SwiftUI, MCP и AI agents каждые 20 минут.
```

Модель вызывает `configure_tech_radar`. Новая конфигурация сохраняется в SQLite, а планировщик обновляет интервал без перезапуска сервера.

### 3.3. Проверка фонового агента

Пользователь пишет:

```text
Когда радар запускался последний раз и когда будет следующий сбор?
```

Модель вызывает `get_tech_radar_status` и возвращает состояние расписания, последнюю ошибку и статистику последнего запуска.

### 3.4. Автоматическая доставка

Раз в заданный период сервер заранее формирует и сохраняет digest. macOS-приложение проверяет наличие нового digest, передаёт его модели и показывает локальное уведомление.

Это отдельный этап: MCP работает по модели request/response и сам не может инициировать сообщение в подключённом клиенте.

## 4. Границы первой версии

### Входит в MVP

- Hacker News как единственный источник;
- настраиваемые темы и интервал сбора;
- периодический сбор через APScheduler;
- SQLite как основное хранилище;
- восстановление расписания после перезапуска;
- детерминированная агрегация без вызова LLM внутри Python-сервера;
- MCP-инструменты настройки, чтения digest и проверки состояния;
- ручной запуск сбора для разработки и демонстрации;
- тесты API-клиента, хранилища, агрегации, планировщика и MCP-схем;
- полное удаление старого GitHub-инструмента и его токена.

### Не входит в MVP

- анализ полного текста статей;
- scraping страниц и комментариев;
- sentiment analysis;
- embeddings и vector database;
- несколько пользователей и авторизация;
- распределённый scheduler;
- несколько процессов Uvicorn;
- Telegram, email и push-уведомления;
- автоматические торговые или иные внешние действия.

## 5. Ключевые архитектурные решения

### 5.1. Один MCP-сервер

Tech Radar добавляется в существующий Streamable HTTP MCP-сервер на `127.0.0.1:8000/mcp`. Swift-клиент уже динамически читает `tools/list`, поэтому отдельный MCP endpoint и жёстко заданные Swift-модели для новых инструментов не нужны.

### 5.2. GitHub-инструмент удаляется

`get_repository_summary`, GitHub client/models/tests и `GITHUB_TOKEN` удаляются. Сервер становится отдельным Tech Radar без совместимости с предыдущим учебным инструментом.

Python package переименовывается:

```text
github_mcp_server -> tech_radar_mcp_server
```

Основная команда запуска:

```text
aiadvent-tech-radar-mcp
```

Старый console script `aiadvent-github-mcp` удаляется.

### 5.3. SQLite хранит доменные данные и конфигурацию

В SQLite сохраняются:

- настройки радара;
- публикации;
- временные снимки рейтинга и комментариев;
- история запусков коллектора;
- готовые агрегированные digest;
- состояние доставки digest.

Путь по умолчанию:

```text
MCPServer/data/tech_radar.sqlite3
```

Каталог `MCPServer/data/` исключается из Git. Для тестов каждый test case получает временную базу.

### 5.4. Расписание восстанавливается из нашей БД

Конфигурация расписания хранится в таблице `radar_config`. При старте сервер читает её и регистрирует APScheduler jobs с фиксированными идентификаторами и `replace_existing=True`.

Это проще и прозрачнее отдельного сериализованного APScheduler JobStore. Источником истины остаётся наша таблица, а не внутренний формат библиотеки планировщика.

### 5.5. LLM не вызывается из фонового Python job

Scheduler собирает данные и рассчитывает факты детерминированно. Текстовый ответ создаёт уже существующий AIAdvent Agent после MCP tool call.

Преимущества:

- нет второго OpenAI-клиента и второго места хранения API key;
- фоновая работа не тратит токены;
- агрегацию легко тестировать;
- ошибки модели не влияют на сбор данных.

## 6. Общая архитектура

```mermaid
flowchart LR
    HN["Hacker News API"]
    C["Periodic collector"]
    DB[("SQLite")]
    A["Digest aggregator"]
    S["APScheduler"]
    MCP["FastMCP tools"]
    SW["Swift MCP client"]
    AG["AIAdvent Agent"]
    UI["Chat / notification"]

    S -->|"каждые 15 минут"| C
    C --> HN
    C --> DB
    S -->|"каждые 6 часов"| A
    A --> DB
    MCP --> DB
    SW --> MCP
    AG --> SW
    AG --> UI
```

Поток одного фонового запуска:

```text
APScheduler
    -> HackerNewsClient
    -> top/new story IDs
    -> новые и отслеживаемые story details
    -> topic matcher
    -> SQLite transaction
    -> collection_runs status
```

Поток пользовательского запроса:

```text
User
    -> AIAdvent Agent
    -> get_tech_digest MCP tool
    -> SQLite queries + deterministic aggregation
    -> structured JSON
    -> Agent generates final text
```

## 7. Расписание

Значения по умолчанию:

| Job | Интервал | Назначение |
|---|---:|---|
| `tech-radar-collect` | 15 минут | Получить новые данные и сохранить snapshots |
| `tech-radar-build-digest` | 6 часов | Построить и сохранить digest за последние 24 часа |
| `tech-radar-cleanup` | ежедневно в 03:30 UTC | Удалить устаревшие технические данные |

Настройки jobs:

- `max_instances=1`, чтобы один job не выполнялся параллельно сам с собой;
- `coalesce=True`, чтобы после паузы не запускать сразу все пропущенные интервалы;
- `misfire_grace_time` не менее одного интервала;
- единый `asyncio.Lock` для scheduled и ручного запуска коллектора;
- все timestamps хранятся в UTC;
- для отображения пользователю время форматируется в локальной timezone приложения.

Поведение при старте:

1. открыть БД и выполнить миграции;
2. создать конфигурацию по умолчанию, если её ещё нет;
3. зарегистрировать jobs;
4. если успешного сбора не было дольше одного интервала, запустить сбор сразу;
5. открыть MCP endpoint.

Поведение при завершении:

1. перестать принимать новые scheduler jobs;
2. дождаться текущей короткой транзакции;
3. корректно закрыть HTTP client и SQLite connection;
4. завершить MCP server.

## 8. Конфигурация радара

Конфигурация по умолчанию:

```json
{
  "enabled": true,
  "topics": [
    "swift",
    "swiftui",
    "ios",
    "xcode",
    "apple developer",
    "mcp",
    "model context protocol",
    "ai agent",
    "llm"
  ],
  "collection_interval_minutes": 15,
  "digest_interval_hours": 6,
  "digest_window_hours": 24,
  "top_story_limit": 60,
  "new_story_limit": 100
}
```

Ограничения:

- от 1 до 20 тем;
- длина темы от 2 до 50 символов;
- темы нормализуются: trim, lowercase, удаление дублей;
- `collection_interval_minutes`: 5–1440;
- `digest_interval_hours`: 1–168;
- `digest_window_hours`: 1–168;
- `top_story_limit`: 10–100;
- `new_story_limit`: 10–200.

## 9. Схема SQLite

### 9.1. `schema_version`

```sql
CREATE TABLE schema_version (
    version INTEGER NOT NULL
);
```

Нужна для последовательных миграций без удаления пользовательской базы.

### 9.2. `radar_config`

```sql
CREATE TABLE radar_config (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    enabled INTEGER NOT NULL,
    topics_json TEXT NOT NULL,
    collection_interval_minutes INTEGER NOT NULL,
    digest_interval_hours INTEGER NOT NULL,
    digest_window_hours INTEGER NOT NULL,
    top_story_limit INTEGER NOT NULL,
    new_story_limit INTEGER NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
```

В MVP используется одна конфигурация, поэтому `id = 1`.

### 9.3. `stories`

```sql
CREATE TABLE stories (
    hn_id INTEGER PRIMARY KEY,
    story_type TEXT NOT NULL,
    title TEXT,
    url TEXT,
    domain TEXT,
    author TEXT,
    published_at TEXT,
    first_seen_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL,
    matched_topics_json TEXT NOT NULL,
    is_deleted INTEGER NOT NULL DEFAULT 0,
    is_dead INTEGER NOT NULL DEFAULT 0
);
```

Даже публикации без совпавших тем кратковременно сохраняются, чтобы не загружать один и тот же item при каждом чтении `newstories`.

### 9.4. `story_snapshots`

```sql
CREATE TABLE story_snapshots (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    hn_id INTEGER NOT NULL REFERENCES stories(hn_id) ON DELETE CASCADE,
    source_list TEXT NOT NULL,
    list_rank INTEGER,
    score INTEGER NOT NULL,
    comment_count INTEGER NOT NULL,
    collected_at TEXT NOT NULL,
    UNIQUE (hn_id, source_list, collected_at)
);

CREATE INDEX idx_story_snapshots_story_time
    ON story_snapshots(hn_id, collected_at);

CREATE INDEX idx_story_snapshots_time
    ON story_snapshots(collected_at);
```

### 9.5. `collection_runs`

```sql
CREATE TABLE collection_runs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    trigger_type TEXT NOT NULL,
    status TEXT NOT NULL,
    started_at TEXT NOT NULL,
    finished_at TEXT,
    fetched_items INTEGER NOT NULL DEFAULT 0,
    new_items INTEGER NOT NULL DEFAULT 0,
    matched_items INTEGER NOT NULL DEFAULT 0,
    snapshots_written INTEGER NOT NULL DEFAULT 0,
    error_message TEXT
);

CREATE INDEX idx_collection_runs_started_at
    ON collection_runs(started_at);
```

`trigger_type` принимает `scheduled`, `startup` или `manual`. `status` принимает `running`, `succeeded`, `partial` или `failed`.

### 9.6. `digests`

```sql
CREATE TABLE digests (
    id TEXT PRIMARY KEY,
    period_start TEXT NOT NULL,
    period_end TEXT NOT NULL,
    generated_at TEXT NOT NULL,
    config_updated_at TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    delivered_at TEXT,
    UNIQUE (period_start, period_end, config_updated_at)
);

CREATE INDEX idx_digests_generated_at
    ON digests(generated_at);
```

`id` — стабильный UUID, который клиент использует для защиты от повторной доставки одного digest.

### 9.7. Режим и целостность SQLite

При открытии соединения включить:

```sql
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;
PRAGMA busy_timeout = 5000;
```

Запись одного collection run выполняется транзакционно. Если обработка отдельных HN items завершилась ошибкой, успешные элементы можно сохранить, а run отметить как `partial`.

## 10. Алгоритм сбора

### 10.1. Получение списка кандидатов

1. Получить первые `top_story_limit` IDs из `topstories`.
2. Получить первые `new_story_limit` IDs из `newstories`.
3. Объединить IDs, сохранив источник списка и rank.
4. Ограничить конкурентные запросы деталей через semaphore, например до 10.

### 10.2. Оптимизация внешних запросов

Детали item загружаются, если выполняется хотя бы одно условие:

- ID ещё отсутствует в `stories`;
- публикация совпала с одной из тем и её snapshot устарел;
- публикация находится в top list и наблюдается менее 72 часов;
- предыдущий item response был неполным и требуется повторная попытка.

Не совпавшие с темами старые items повторно не загружаются. Это заметно снижает число запросов по сравнению с полным перечитыванием top/new списков каждые 15 минут.

### 10.3. Нормализация item

Сохраняются:

- `id`;
- `type`;
- `title`;
- `url`;
- домен из URL;
- `by`;
- `time` как ISO-8601 UTC;
- `score`;
- `descendants` как число комментариев;
- `deleted` и `dead`.

Ответы без обязательного `id` считаются некорректными. Deleted/dead items не участвуют в digest, но сохраняются для корректной истории.

### 10.4. Topic matching

В MVP поиск выполняется только по нормализованному title:

- регистр игнорируется;
- одиночные слова сравниваются по границам слов;
- фразы сравниваются как нормализованная подстрока;
- одна публикация может соответствовать нескольким темам;
- `Swift` не должен совпадать с частью более длинного слова.

Полный текст внешних страниц и комментарии не скачиваются.

## 11. Алгоритм агрегации

Digest строится за окно `[period_start, period_end]`.

Для каждой подходящей публикации выбираются первый и последний snapshot внутри окна:

```text
score_delta = last_score - first_score
comments_delta = last_comments - first_comments
observed_hours = max(last_time - first_time, 1 hour)
score_velocity = score_delta / observed_hours
comment_velocity = comments_delta / observed_hours
momentum = score_delta + 2 * comments_delta
```

Если внутри окна есть только один snapshot:

- `score_delta` и `comments_delta` равны `null`, а не выдуманному нулю;
- публикация может попасть в `new_stories` и `most_discussed` по текущим значениям;
- она не участвует в рейтинге `fastest_rising`.

Digest содержит:

- число новых совпавших публикаций;
- число наблюдавшихся публикаций;
- распределение по темам;
- самые быстрорастущие публикации;
- самые обсуждаемые публикации;
- популярные домены;
- публикации с наибольшим ростом комментариев;
- начало и конец окна;
- свежесть данных;
- состояние последнего collection run;
- предупреждения о неполных данных.

Сортировка `fastest_rising`:

1. `momentum` по убыванию;
2. `score_velocity` по убыванию;
3. последний score по убыванию;
4. HN ID для стабильного результата.

Агрегатор не пишет художественный summary. Он возвращает проверяемые факты, ссылки и метрики; формулировку создаёт модель.

## 12. MCP-инструменты

### 12.1. `configure_tech_radar`

Назначение: создать или обновить локальное расписание и темы наблюдения.

Вход:

| Параметр | Тип | Обязательный | По умолчанию |
|---|---|---:|---|
| `topics` | `array[string]` | да | — |
| `collection_interval_minutes` | `integer` | нет | текущее значение |
| `digest_interval_hours` | `integer` | нет | текущее значение |
| `digest_window_hours` | `integer` | нет | текущее значение |
| `enabled` | `boolean` | нет | текущее значение |

Результат:

```json
{
  "enabled": true,
  "topics": ["swift", "swiftui", "mcp", "ai agent"],
  "collection_interval_minutes": 20,
  "digest_interval_hours": 6,
  "digest_window_hours": 24,
  "next_collection_at": "2026-06-28T12:20:00Z",
  "next_digest_at": "2026-06-28T18:00:00Z",
  "updated_at": "2026-06-28T12:00:00Z"
}
```

После успешной транзакции инструмент обновляет scheduler jobs. При ошибке reschedule прежняя конфигурация должна остаться рабочей либо инструмент должен явно сообщить о несогласованном состоянии.

### 12.2. `get_tech_digest`

Назначение: вернуть агрегированную сводку из накопленных данных.

Вход:

| Параметр | Тип | Обязательный | По умолчанию |
|---|---|---:|---|
| `window_hours` | `integer`, 1–168 | нет | 24 |
| `topics` | `array[string]` | нет | темы из config |
| `limit` | `integer`, 1–30 | нет | 10 |
| `prefer_cached` | `boolean` | нет | `true` |

Инструмент не обращается к Hacker News, если в базе уже есть подходящие данные. Это важно: пользовательский запрос читает результат фоновой работы, а не маскирует отсутствие scheduler обычным API-вызовом.

Пример результата:

```json
{
  "status": "ready",
  "digest_id": "85300a20-4308-4d5f-a446-e4d22642ec52",
  "source": "hacker_news",
  "period_start": "2026-06-27T12:00:00Z",
  "period_end": "2026-06-28T12:00:00Z",
  "generated_at": "2026-06-28T12:00:03Z",
  "topics": ["swift", "swiftui", "mcp", "ai agent"],
  "totals": {
    "matched_stories": 18,
    "new_stories": 11,
    "snapshots": 74
  },
  "topic_breakdown": [
    {"topic": "mcp", "story_count": 7},
    {"topic": "swift", "story_count": 4}
  ],
  "fastest_rising": [
    {
      "hn_id": 123456,
      "title": "Example story",
      "url": "https://example.com/article",
      "hn_url": "https://news.ycombinator.com/item?id=123456",
      "topics": ["mcp"],
      "score": 310,
      "comments": 94,
      "score_delta": 180,
      "comments_delta": 42,
      "momentum": 264
    }
  ],
  "most_discussed": [],
  "top_domains": [],
  "data_freshness": {
    "last_successful_collection_at": "2026-06-28T11:55:00Z",
    "is_stale": false
  },
  "warnings": []
}
```

Статусы:

- `ready` — данных достаточно;
- `empty` — сбор прошёл, совпадений нет;
- `warming_up` — ещё недостаточно snapshots для динамики;
- `stale` — данные есть, но последний успешный сбор слишком старый;
- `unavailable` — успешных сборов ещё не было.

### 12.3. `get_tech_radar_status`

Назначение: диагностировать фоновую работу.

Входных параметров нет.

Результат содержит:

- включён ли радар;
- активные topics;
- текущие интервалы;
- время следующего collection и digest jobs;
- время и результат последнего запуска;
- число stories, snapshots и digests;
- путь к базе без раскрытия секретов;
- признак stale;
- последнюю безопасную ошибку.

### 12.4. `run_tech_collection_now`

Назначение: ручной запуск для разработки, Inspector и явного запроса пользователя.

Вход:

```json
{
  "wait_for_completion": true
}
```

В MVP инструмент может всегда ждать короткий запуск и вернуть `CollectionRunResult`. Если collector уже работает, новый запуск не создаётся; возвращается состояние текущего run.

Описание инструмента должно предупреждать модель не вызывать его перед каждым digest. В production можно скрывать инструмент переменной `ENABLE_MANUAL_COLLECTION_TOOL=false`.

## 13. Python-модели результата

Все MCP inputs и outputs описываются Pydantic-моделями с `extra="forbid"`.

Основные модели:

```text
RadarConfiguration
RadarConfigurationResult
CollectionRunResult
RadarStatus
StoryMetric
TopicCount
DomainCount
DigestTotals
DataFreshness
TechDigest
```

Нельзя возвращать из инструмента необработанные SQLite rows или произвольный `dict` без схемы. Стабильная схема упрощает tool calling и тестирование Swift-интеграции.

## 14. Структура Python-проекта

```text
MCPServer/
├── .env.example
├── data/                         # gitignored
├── pyproject.toml
├── README.md
├── src/
│   └── tech_radar_mcp_server/
│       ├── __init__.py
│       ├── aggregator.py
│       ├── database.py
│       ├── hacker_news_client.py
│       ├── matcher.py
│       ├── models.py
│       ├── server.py
│       └── service.py
└── tests/
    ├── conftest.py
    ├── test_aggregator.py
    ├── test_database.py
    ├── test_hacker_news_client.py
    ├── test_matcher.py
    ├── test_server.py
    └── test_service.py
```

## 15. Зависимости

Сохранить:

```text
httpx>=0.28,<1
mcp[cli]>=1.27,<2
python-dotenv>=1.0,<2
```

Добавить:

```text
apscheduler>=3.11,<4
uvicorn>=0.34,<1
```

SQLite использовать через стандартный `sqlite3`, без SQLAlchemy в MVP. Все DB-операции короткие; при необходимости они выполняются через `asyncio.to_thread`, чтобы не блокировать event loop сетевого сервера.

Версию APScheduler фиксируем в ветке 3.x, потому что API веток 3.x и 4.x существенно различается. Переход на 4.x должен быть отдельной задачей.

## 16. Lifecycle ASGI/FastMCP

Планировщик нельзя создавать при обычном import модуля: это ломает тесты и может привязать scheduler к неправильному event loop.

Инициализация выполняется во внешнем ASGI lifespan Uvicorn/Starlette:

```text
startup
    -> create database
    -> run migrations
    -> create shared httpx.AsyncClient
    -> create collector and aggregator
    -> start AsyncIOScheduler
    -> optionally enqueue startup collection

shutdown
    -> stop scheduler
    -> close HTTP client
    -> close database resources
```

MCP tools получают сервисы из application context либо через созданный при startup container. Глобальный `mcp` может оставаться для совместимости с текущими schema tests, но не должен запускать фоновые jobs при импорте.

Критический нюанс: внутренний FastMCP lifespan нельзя использовать как lifecycle scheduler в `stateless_http=True`. В этом режиме он может создаваться для отдельных MCP-запросов/сессий. Поэтому `mcp.streamable_http_app()` оборачивается внешним application lifespan, который одновременно держит `mcp.session_manager.run()` и единственный `TechRadarService` на протяжении всей жизни процесса Uvicorn.

## 17. Обработка ошибок

### Hacker News API

Обработать:

- timeout;
- DNS/network error;
- `429` и `5xx`;
- некорректный JSON;
- `null` item;
- отсутствующие поля;
- deleted/dead story;
- частичный отказ нескольких item requests.

Для временных сетевых ошибок применить до двух повторов с коротким exponential backoff и jitter. Ошибки отдельных items не должны отменять весь run.

### SQLite

Обработать:

- невозможность создать каталог или файл;
- повреждённую/неподдерживаемую schema version;
- lock timeout;
- ошибку миграции;
- rollback незавершённой транзакции.

При невозможности открыть БД сервер должен завершить startup с понятной ошибкой, а не работать без persistence.

### Scheduler

- один job не должен перекрываться со следующим;
- не создавать дубликаты jobs после перезапуска;
- ошибка collection job логируется в `collection_runs`;
- ошибка одного запуска не останавливает scheduler;
- изменение config должно быть атомарно относительно reschedule;
- отключённый радар не выполняет collection/digest jobs, но исторические digest остаются доступными.

### Безопасность сообщений

В MCP result и логах не возвращать:

- OpenAI key;
- полный environment;
- stack trace;
- произвольное содержимое локальных файлов.

## 18. Retention

Значения для MVP:

- не совпавшие с темами stories без snapshots: 7 дней;
- matched stories и snapshots: 30 дней;
- collection runs: 90 дней;
- digests: 180 дней;
- последний успешный digest никогда не удалять единственным cleanup-запросом.

Cleanup выполняется небольшими транзакциями. После большого удаления не запускать `VACUUM` на каждом цикле; это отдельная редкая maintenance-операция.

## 19. Swift-интеграция

### 19.1. Обычный чат

Текущий Swift MCP client уже:

- выполняет `tools/list`;
- динамически передаёт schemas модели;
- вызывает MCP tool;
- возвращает result модели.

Поэтому для ручного запроса digest изменения Swift-контракта не требуются. Нужно только проверить, что новые structured results корректно сериализуются существующим `JSONValue`.

### 19.2. Автоматическая локальная доставка

После готовности серверного MVP добавить macOS-only компонент:

```text
TechDigestDeliveryCoordinator
```

Он должен:

1. пока приложение запущено, раз в 15 минут проверять `get_tech_radar_status` или latest digest metadata;
2. сравнивать `digest_id` с последним доставленным ID в локальном storage;
3. если digest новый, запускать специальный метод Agent для формирования summary;
4. сохранять итоговый ответ в chat history как системно инициированный digest;
5. показывать локальное macOS notification;
6. записывать доставленный `digest_id`, чтобы исключить дубль.

Coordinator не должен симулировать пользовательское сообщение в UI. Для scheduled run нужен явный тип источника сообщения, например `scheduledDigest`.

### 19.3. Ограничение local 24/7

Локальный MCP-сервер работает только пока запущен его процесс. Если Mac выключен или спит, сбор не выполняется. После пробуждения `coalesce=True` запускает один актуальный сбор, а не все пропущенные.

Для настоящего режима 24/7 нужны:

- always-on Mac с `launchd`; либо
- VPS/container hosting с persistent volume; либо
- Railway/Fly.io/Render с гарантированным постоянно работающим процессом и SQLite volume.

SQLite и scheduler предполагают ровно один server instance. Горизонтальное масштабирование потребует PostgreSQL и отдельного worker/scheduler.

## 20. Конфигурация окружения

Добавить в `.env.example`:

```env
TECH_RADAR_DB_PATH=./data/tech_radar.sqlite3
TECH_RADAR_ENABLED=true
TECH_RADAR_COLLECTION_INTERVAL_MINUTES=15
TECH_RADAR_DIGEST_INTERVAL_HOURS=6
TECH_RADAR_DIGEST_WINDOW_HOURS=24
TECH_RADAR_HTTP_TIMEOUT_SECONDS=15
ENABLE_MANUAL_COLLECTION_TOOL=true
```

Приоритет настроек:

1. существующая запись в `radar_config`;
2. environment defaults при первом создании базы;
3. значения, зашитые в модели как безопасный fallback.

Изменение environment после создания config не должно молча перезаписывать пользовательские настройки в SQLite.

## 21. Логирование и наблюдаемость

Для каждого run логировать структурированные поля:

```text
run_id
trigger_type
started_at
duration_ms
candidate_count
fetched_items
matched_items
snapshots_written
status
```

Не логировать полный payload всех публикаций. Ошибка конкретного item может содержать его HN ID и класс ошибки, но не stack trace в пользовательском MCP result.

`get_tech_radar_status` служит пользовательской observability-точкой, чтобы не требовать доступа к Terminal во время демонстрации.

## 22. Этапы реализации

### Этап 1. Замена Python package

- переименовать package в `tech_radar_mcp_server`;
- удалить GitHub client/models/tools/tests;
- удалить `GITHUB_TOKEN` из `.env.example`;
- добавить console script `aiadvent-tech-radar-mcp`;
- обновить README, imports и тесты;
- убедиться, что `tools/list` не содержит `get_repository_summary`.

Результат: самостоятельный Tech Radar server на прежнем MCP endpoint.

### Этап 2. Модели и SQLite

- добавить Pydantic-модели Tech Radar;
- реализовать database path resolution;
- добавить migration runner и schema version 1;
- реализовать repositories для config, stories, snapshots, runs и digests;
- включить WAL, foreign keys и busy timeout;
- добавить retention queries;
- покрыть транзакции тестами.

Результат: данные сохраняются и читаются после повторного открытия процесса.

### Этап 3. Hacker News client

- реализовать чтение top/new IDs;
- реализовать чтение item;
- добавить timeout, retries и безопасные ошибки;
- ограничить concurrency;
- декодировать missing/deleted/dead items;
- написать MockTransport tests.

Результат: внешний источник изолирован и полностью тестируется без реальной сети.

### Этап 4. Matcher и collector

- реализовать нормализацию topics;
- реализовать word/phrase matching;
- реализовать выбор новых и отслеживаемых IDs;
- сохранять story и snapshots транзакционно;
- записывать `collection_runs` для success/partial/failure;
- добавить lock от параллельного выполнения;
- протестировать повторный сбор и отсутствие дублей.

Результат: один ручной collection run создаёт корректную историю.

### Этап 5. Aggregator

- реализовать выбор первого/последнего snapshot;
- рассчитать delta, velocity и momentum;
- построить breakdown по topics и domains;
- обработать один snapshot и пустое окно;
- добавить data freshness и warnings;
- сохранять scheduled digest в таблицу `digests`;
- обеспечить детерминированную сортировку.

Результат: из фиксированного набора snapshots всегда получается один ожидаемый digest.

### Этап 6. Scheduler и lifecycle

- добавить APScheduler 3.x;
- создать jobs с постоянными IDs;
- запускать scheduler внутри lifespan;
- восстановить config при старте;
- реализовать startup catch-up;
- реализовать reschedule после изменения config;
- корректно завершать scheduler;
- тестировать scheduler с короткими тестовыми интервалами или прямым вызовом job functions без sleep.

Результат: данные появляются без MCP-вызова и расписание переживает рестарт.

### Этап 7. MCP tools

- зарегистрировать `configure_tech_radar`;
- зарегистрировать `get_tech_digest`;
- зарегистрировать `get_tech_radar_status`;
- зарегистрировать dev-only `run_tech_collection_now`;
- добавить описания и ограничения параметров через `Annotated` + `Field`;
- проверить итоговый `inputSchema` через `mcp.list_tools()`;
- проверить реальные calls через MCP Inspector.

Результат: модель может настраивать радар и получать агрегированный результат.

### Этап 8. Swift end-to-end

- проверить динамический `tools/list` с новыми инструментами;
- проверить передачу массивов topics и optional arguments;
- проверить большой structured tool result;
- сформировать финальный ответ Agent;
- убедиться, что GitHub tool отсутствует;
- собрать macOS и iOS schemes.

Результат: пользователь получает digest в обычном чате.

### Этап 9. Автоматическая доставка

- добавить macOS delivery coordinator;
- добавить разрешение на локальные notifications;
- хранить последний доставленный `digest_id`;
- создать scheduled agent flow без пользовательского сообщения;
- защититься от дубликатов после перезапуска;
- проверить notification и сохранение ответа в истории.

Результат: при работающих приложении и сервере новый digest появляется автоматически.

### Этап 10. 24/7 deployment

- выбрать `launchd` для локальной демонстрации либо облачный single-instance deployment;
- создать persistent directory/volume для SQLite;
- добавить health/restart policy;
- не запускать больше одного scheduler process;
- провести 24-часовой soak test.

Результат: collector действительно продолжает работу вне ручного Terminal-сеанса.

## 23. План тестирования

### Unit tests

#### Matcher

- trim и lowercase topics;
- удаление дублей;
- word boundaries;
- phrase matching;
- несколько topics у одной story;
- отсутствие ложного partial-word match.

#### Aggregator

- корректные score/comment deltas;
- корректная скорость при нескольких snapshots;
- `null` delta при одном snapshot;
- стабильная сортировка;
- topic/domain counts;
- пустое окно;
- stale data;
- исключение deleted/dead stories;
- limit результата.

#### Database

- schema создаётся на пустом файле;
- повторный startup идемпотентен;
- config переживает reopen;
- story upsert не создаёт дубль;
- snapshot unique constraint работает;
- failed transaction откатывается;
- retention не удаляет нужные данные.

### HTTP client tests

Через `httpx.MockTransport` проверить:

- top/new success;
- item success;
- timeout;
- `429`;
- `5xx` с retry;
- invalid JSON;
- `null` item;
- missing fields;
- deleted/dead item;
- частичный сбой batch.

### Collector tests

- первый запуск сохраняет новые items;
- повторный запуск не перечитывает все неизменные unmatched items;
- matched story получает новый snapshot;
- duplicate IDs из top/new обрабатываются один раз;
- scheduled и manual runs не выполняются параллельно;
- partial run сохраняет успешные items;
- run statistics соответствуют фактическим операциям.

### Scheduler tests

- jobs имеют ожидаемые IDs;
- disabled config не запускает сбор;
- reschedule меняет next run;
- повторная инициализация не создаёт дубликаты;
- startup catch-up запускается только при stale data;
- job exception не останавливает scheduler.

### MCP schema tests

- `tools/list` содержит все инструменты;
- required fields совпадают с контрактом;
- числовые min/max присутствуют в JSON Schema;
- `topics` имеет тип array of string;
- outputs сериализуются без произвольных типов Python;
- `get_repository_summary` отсутствует в `tools/list`.

### Integration tests

- временная SQLite DB + MockTransport + collector + aggregator;
- два collection runs создают ненулевую динамику;
- `get_tech_digest` возвращает эту динамику без внешнего HTTP-запроса;
- restart container восстанавливает config и данные;
- изменение topics влияет на следующий digest.

### Ручные проверки

- MCP Inspector: list/configure/status/run/digest;
- реальный HN API;
- остановка и повторный запуск сервера;
- отсутствие duplicate jobs;
- macOS Agent tool-call loop;
- локальное notification после появления нового digest;
- macOS и iOS build.

## 24. Acceptance criteria

Функция считается реализованной, если выполнены все условия:

1. Сервер стартует с пустой БД без ручной подготовки файла.
2. После старта collector автоматически выполняется по расписанию.
3. В SQLite появляются stories, snapshots и collection run.
4. После перезапуска данные и пользовательская конфигурация сохраняются.
5. Повторный startup не создаёт duplicate scheduler jobs.
6. `get_tech_digest` возвращает агрегат из сохранённых snapshots.
7. В агрегате видны не только текущие score/comments, но и их изменение во времени.
8. При отсутствии данных инструмент честно возвращает `warming_up` или `unavailable`.
9. `get_tech_radar_status` показывает последний и следующий запуск.
10. `configure_tech_radar` изменяет расписание без рестарта.
11. Сбой Hacker News API фиксируется, но не останавливает будущие jobs.
12. GitHub-инструмент, его client code и `GITHUB_TOKEN` полностью удалены.
13. Python tests проходят.
14. macOS и iOS schemes собираются.
15. Агент получает tool result и формирует финальный digest в обычном чате.

Для заявления о полноценной автоматической выдаче дополнительно должны быть выполнены:

16. Новый digest доставляется без ручного сообщения пользователя.
17. Один `digest_id` не доставляется повторно.
18. Процесс развёрнут с restart policy и persistent storage.

## 25. Сценарий демонстрации

### Подготовка

```bash
cd MCPServer
uv sync --extra dev
uv run aiadvent-tech-radar-mcp
```

### Через MCP Inspector

1. Подключиться к `http://127.0.0.1:8000/mcp`.
2. Вызвать `get_tech_radar_status`.
3. Вызвать `configure_tech_radar` с темами `swift`, `mcp`, `ai agent`.
4. Вызвать `run_tech_collection_now`.
5. После первого запуска получить `get_tech_digest` и увидеть `warming_up` или новые stories.
6. После второго snapshot получить динамику score/comments.
7. Перезапустить сервер и показать, что status и данные сохранились.

### Через AIAdvent

Примеры запросов:

```text
Настрой мой тех-радар: Swift, SwiftUI, MCP и AI agents, сбор каждые 15 минут.
```

```text
Покажи главные технологические темы и самые быстрорастущие обсуждения за последние 24 часа.
```

```text
Проверь, нормально ли работает фоновый сбор и когда он запустится снова.
```

## 26. Риски и меры

| Риск | Последствие | Мера |
|---|---|---|
| Сервер запущен несколькими workers | duplicate collection jobs | один Uvicorn worker; позже отдельный worker service |
| Mac спит | пропущенные интервалы | `coalesce=True`, startup catch-up, для 24/7 — hosting |
| HN API временно недоступен | неполный digest | retries, partial status, сохранение предыдущего digest |
| Слишком широкие темы (`ai`) | много шума | phrases, topic limits, настраиваемый список |
| Только один snapshot | невозможно вычислить рост | `warming_up`, не выдумывать delta |
| Рост SQLite | диск заполняется | retention и индексы |
| Scheduler стартует при import | нестабильные тесты/event loop | запуск только в lifespan |
| Изменение APScheduler API | несовместимость | pin `>=3.11,<4` |
| MCP не поддерживает server push | digest не появляется сам | отдельный delivery coordinator/channel |
| Модель вызывает manual collection слишком часто | лишняя нагрузка | точное tool description и production feature flag |

## 27. Порядок поставки

Рекомендуется разделить работу на три инкремента:

### Инкремент A — Scheduled data pipeline

Python package, SQLite, HN client, collector, scheduler, status и тесты.

### Инкремент B — Aggregated MCP result

Aggregator, digest storage, MCP tools и end-to-end ответ в AIAdvent chat.

### Инкремент C — Proactive agent

Автоматическая доставка, notification, защита от дублей и 24/7 deployment.

Инкременты A и B закрывают основную техническую задачу: данные сохраняются, сбор выполняется по расписанию, MCP возвращает агрегированный результат. Инкремент C превращает решение из периодического backend-сервиса в действительно проактивного агента.

## 28. Итоговый Definition of Done

```text
Hacker News API
    -> scheduled collection
    -> persistent SQLite history
    -> deterministic aggregation
    -> MCP structured result
    -> AIAdvent final summary
    -> optional proactive notification
```

Ключевой демонстрируемый эффект: агент отвечает не просто текущими данными из внешнего API, а использует накопленную им самим историю и показывает, что изменилось за заданный период.
