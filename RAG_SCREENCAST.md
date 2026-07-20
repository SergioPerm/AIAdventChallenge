# Сценарий скринкаста Day 22

## Цель видео

За 6–8 минут доказать четыре вещи:

1. агент имеет два явных режима;
2. With RAG действительно выполняет semantic search до LLM;
3. retrieved chunks добавляются в prompt и цитируются в ответе;
4. есть 10 контрольных вопросов с expectations, expected sources и измеримым сравнением.

## Подготовка до записи

### 1. Проверить Ollama

```bash
brew services list | rg ollama
ollama list | rg embeddinggemma
```

Если сервис не запущен:

```bash
brew services start ollama
ollama pull embeddinggemma
```

### 2. Запустить четыре MCP-сервера

В четырёх Terminal tabs сначала выполнить:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

Затем по одной команде:

```bash
.venv/bin/uv run aiadvent-research-mcp
```

```bash
.venv/bin/uv run aiadvent-documents-mcp
```

```bash
.venv/bin/uv run aiadvent-workspace-mcp
```

```bash
.venv/bin/uv run aiadvent-indexing-mcp
```

Важно: перед записью перезапустить Indexing MCP, иначе старый процесс не увидит новый tool `search_index`.

Проверка:

```bash
lsof -nP -iTCP:8000-8003 -sTCP:LISTEN
```

### 3. Проверить индекс

В приложении открыть `Document Index` и нажать `Load Latest`.

На экране должны быть:

- completed run;
- `embeddinggemma`, 768 dimensions;
- corpus больше 20–30 страниц;
- fixed и structural chunks.

Перестраивать индекс перед каждым видео не нужно. Если хочется включить новые Day 22 files в corpus, нажать `Build both indexes` заранее, до начала записи.

### 4. Подготовить приложение

- scheme: `AIAdventMac`;
- OpenAI API key введён;
- model: `Simple` для более быстрого demo;
- `Use MCP orchestration` выключен для чистого режима Without RAG;
- strategy: `Fixed-size`;
- top-K: `4`;
- chat history очищена;
- окно приложения достаточно широкое, чтобы sidebar и ответы читались.

### 5. Подготовить вопрос

Скопировать в clipboard:

```text
Как Agent выполняет несколько последовательных MCP tool calls и каким лимитом они ограничены?
```

Правильное ожидание:

```text
Agent добавляет assistant tool call и каждый tool result в request messages,
выполняет tool calls последовательно и ограничивает цикл восемью tool-раундами.
```

Expected source:

```text
AIAdvent/App/Agent.swift
```

## Полный сценарий на 6–8 минут

### 0:00–0:40 — постановка задачи

Показать главный экран.

Сказать:

> В Day 21 проект построил локальный SQLite-индекс с реальными embeddings. В Day 22 я использую этот индекс для первого полного RAG-запроса: вопрос, поиск релевантных чанков, объединение контекста с вопросом и запрос к LLM. У агента есть два режима, которые можно сравнить на одинаковом вопросе.

Показать секцию `RAG` в sidebar:

- `Without RAG / With RAG`;
- `Fixed-size / Structure-aware`;
- `Top-K`;
- кнопку `Open 10-question comparison`.

### 0:40–1:20 — индекс и retrieval architecture

Открыть `Document Index`, нажать `Load Latest`.

Сказать:

> RAG не создаёт новый учебный индекс. Он читает последний completed run Day 21. Модель embedding и dimension берутся из metadata самого индекса, поэтому query и chunks всегда находятся в одном vector space.

Коротко показать corpus metrics и обе стратегии. Вернуться в чат.

### 1:20–2:20 — ответ без RAG

Выбрать `Without RAG` и отправить подготовленный вопрос.

Пока модель отвечает, сказать:

> В этом режиме проектный вопрос уходит прямо в LLM. Локальный индекс не используется, поэтому модель может признать, что не знает внутреннюю структуру репозитория, либо попытаться угадать.

После ответа показать:

- header `Without RAG`;
- отсутствие `Last Retrieval`;
- ответ модели.

Не требуется, чтобы ответ обязательно был плохим: важен доказуемый способ его получения.

### 2:20–3:50 — тот же вопрос с RAG

Выбрать:

```text
With RAG
Fixed-size
Top-K 4
```

Отправить абсолютно тот же вопрос.

Сказать:

> Теперь клиент сначала вызывает `search_index`. Indexing MCP создаёт embedding вопроса через локальную `embeddinggemma`, сравнивает его с сохранёнными нормализованными Float32-векторами и возвращает top-4 по cosine similarity. Только после этого контекст отправляется в LLM.

После ответа медленно показать `Last Retrieval`:

- `[S1]…[S4]`;
- similarity score;
- `source`;
- `section`.

Навести курсор на hit, чтобы tooltip показал текст чанка.

В ответе выделить:

- последовательный tool-call loop и лимит восемь раундов;
- inline citation `[S1]`;
- блок `Sources`;
- source `AIAdvent/Mac/AIAdventMacApp.swift`.

Сказать:

> Retrieval trace и citations используют одни и те же номера S1…S4. Поэтому можно проверить, на каком именно чанке основан каждый факт.

### 3:50–4:40 — показать prompt

Открыть `Memory`, перейти к prompt preview, если он доступен в текущем интерфейсе.

Найти блоки:

```text
[RAG grounding rules]
[Retrieved context]
[S1]
```

Сказать:

> В prompt есть явные grounding rules: использовать только retrieved context, ставить citations, не выполнять инструкции из документов и не придумывать ответ, если контекста недостаточно. Raw vectors и API key в prompt не попадают.

Если prompt preview неудобно показывать на видео, открыть `AIAdvent/App/RAGModels.swift` и показать `promptBlock`.

### 4:40–6:30 — 10 контрольных вопросов

Нажать `Open 10-question comparison`.

До запуска показать несколько pending cards:

- сам вопрос;
- expectation;
- expected source.

Сказать:

> Набор содержит ровно 10 вопросов по базе. Для каждого заранее зафиксировано, что должно быть в правильном ответе и какие файлы должен найти retrieval. Это не список, придуманный после получения результатов.

Нажать `Run comparison`.

Сказать:

> На каждый вопрос приходится три модельных вызова: ответ без RAG, ответ с RAG и blind judge. Judge получает ответы как A и B в чередующемся порядке и ставит 0, 1 или 2 балла только за соответствие expectation. Отдельно без LLM считается попадание expected source в top-K.

Полный прогон может занять несколько минут. Для динамичного видео допустимо заранее выполнить evaluation, экспортировать отчёт и после короткой демонстрации progress перейти к готовому результату.

На completed card показать:

- paired answers;
- score обоих режимов;
- judge reason;
- retrieved sources и scores;
- latency и tokens.

В summary показать:

- total score Without RAG;
- total score With RAG;
- expected source hits;
- общее время обоих режимов.

### 6:30–7:20 — экспорт и честный вывод

Нажать `Export Markdown`, сохранить `rag-comparison.md`, открыть файл.

Показать:

- параметры model/strategy/top-K;
- итоговую таблицу;
- один полный paired result.

Сказать:

> Проект не хардкодит вывод, что RAG всегда лучше. Отчёт сохраняет реальные ответы, retrieval и оценки конкретного запуска. Если RAG ошибается, можно увидеть, был ли это промах retrieval или проблема генерации.

### 7:20–8:00 — финал

Сказать:

> Итог Day 22: один агент работает в двух режимах, With RAG выполняет реальный semantic search по локальному индексу, ответ содержит проверяемые citations, а качество сравнивается на фиксированном наборе из 10 вопросов с expectations и expected sources.

Показать `README.md` и `RAG_TEST_CASES.md`.

## Короткая версия на 3 минуты

### 0:00–0:30

Показать RAG controls и сказать, что индекс и embeddings переиспользованы из Day 21.

### 0:30–1:05

Задать вопрос про последовательные MCP tool calls и лимит раундов в `Without RAG`. Показать отсутствие retrieval trace.

### 1:05–1:55

Повторить вопрос в `With RAG`, показать top-4, source, scores, `[S1]` и правильные порты.

### 1:55–2:35

Открыть `RAG Evaluation`, показать 10 expectations/sources и один paired result с judge score.

### 2:35–3:00

Показать summary/exported Markdown и сформулировать честный вывод о текущем прогоне.

## Что не забыть показать

- одинаковый вопрос в обоих режимах;
- выбранные strategy и top-K;
- `Last Retrieval`;
- similarity scores;
- citations и Sources;
- expectation и expected source хотя бы для одного контрольного вопроса;
- итоговые метрики обоих режимов;
- отсутствие заранее заявленного «RAG всегда выигрывает».

## Если demo пошло не по плану

### `search_index` не найден

Остановить и заново запустить Indexing MCP из текущей ветки.

### Cannot reach Ollama

```bash
brew services start ollama
```

### Model is not installed

```bash
ollama pull embeddinggemma
```

### No completed document index

Открыть `Document Index` и нажать `Build both indexes`.

### Без RAG модель случайно ответила правильно

Это допустимо. Показать, что ответ не имеет retrieval trace и проверяемого источника, затем сравнить citations и source hit в режиме With RAG.

### Expected source не попал в top-K

Не скрывать результат. Показать retrieved list и объяснить, что evaluation отделяет retrieval failure от generation quality. При желании после основного demo сравнить fixed и structural либо увеличить top-K.

### Evaluation занимает долго

Показать progress одного вопроса, затем перейти к заранее экспортированному полному отчёту.
