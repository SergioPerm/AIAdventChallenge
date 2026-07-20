# Сценарий скринкаста Day 21: индексация документов

## Что нужно доказать в видео

Итог задания состоит из четырёх частей:

1. Есть реальный corpus объёмом больше 20–30 страниц.
2. Один и тот же corpus разбивается двумя стратегиями: fixed-size и structure-aware.
3. Каждый chunk имеет embedding и обязательные метаданные.
4. Индекс физически сохранён локально, а стратегии сравнены количественно и визуально.

В скринкасте недостаточно показать только окно приложения. Нужно показать:

- настройки и запуск pipeline в AIAdventMac;
- итоговые показатели обеих стратегий;
- side-by-side чанки одного файла;
- SQLite-файл и несколько проверочных SQL-запросов;
- generated comparison report.

## Подготовка перед записью

### 1. Перезапустить приложение

После последних изменений остановить текущий Run в Xcode и снова запустить схему `AIAdventMac`.

Новый `Document Index` открывается отдельным resizable-окном.

### 2. Проверить Ollama

```bash
brew services start ollama
ollama list
```

В списке должна быть модель:

```text
embeddinggemma:latest
```

### 3. Запустить четыре MCP-сервера

Во всех окнах Terminal сначала выполнить:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

Далее запустить по одной команде в четырёх отдельных вкладках:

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

Проверка портов:

```bash
lsof -nP -iTCP:8000-8003 -sTCP:LISTEN
```

Должны присутствовать `8000`, `8001`, `8002` и `8003`.

### 4. Подготовить Terminal для SQL

В отдельной вкладке:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
```

Увеличить шрифт Terminal, чтобы SQL-результаты читались в записи.

## Рекомендуемая длительность

Оптимально 6–8 минут:

| Этап | Время |
|---|---:|
| Постановка задачи | 30 секунд |
| Corpus и настройки | 60 секунд |
| Запуск pipeline | 30–60 секунд |
| Общие результаты | 60 секунд |
| Side-by-side chunking | 2 минуты |
| SQLite, embeddings и metadata | 2 минуты |
| Comparison report и вывод | 60 секунд |

## Пошаговый сценарий записи

### Шаг 1. Представить задачу

Открыть корневой `README.md` либо сразу окно приложения.

Что сказать:

> Это Day 21 — индексация документов. Нужно взять корпус не меньше 20–30 страниц, реализовать fixed-size и structure-aware chunking, создать embeddings, сохранить локальный индекс с метаданными и сравнить обе стратегии.

### Шаг 2. Показать архитектуру

Открыть `README.md` и показать Mermaid-схему либо кратко рассказать по интерфейсу.

Что сказать:

> В AIAdvent добавлен отдельный Indexing MCP на порту 8003. Он загружает документы, применяет обе стратегии chunking, отправляет тексты в локальный Ollama, сохраняет Float32 embeddings в SQLite и формирует сравнительный отчёт.

Важно подчеркнуть:

- embeddings полностью локальные;
- исходный код не отправляется в OpenAI;
- production model — `embeddinggemma`;
- fake embedder используется только в automated tests.

### Шаг 3. Открыть Document Index

В главном окне AIAdvent нажать `Document Index` в toolbar или `Build or inspect index` в sidebar.

Растянуть окно так, чтобы две колонки сравнения хорошо помещались на экране.

Показать настройки:

```text
Corpus folder:
/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject

Ollama model:
embeddinggemma

Fixed size: 220
Fixed overlap: 40
Structural max: 320
Structural overlap: 30
```

Что сказать:

> Основной corpus — сам проект AIAdvent. Индексируются Markdown, TXT, Swift, Python, TOML и PDF с текстовым слоем. Generated-папки, `.git`, `.build`, `.venv`, `.pytest_cache`, DerivedData и output исключаются.

Также можно закрыть и снова открыть окно, чтобы показать, что folder/model/chunking settings сохраняются.

### Шаг 4. Запустить или загрузить индекс

Есть два варианта записи.

#### Вариант A — показать полный build

Нажать `Build both indexes`.

Что сказать во время ожидания:

> Pipeline сканирует corpus, извлекает текст, строит оба набора чанков, batch-ами создаёт embeddings через Ollama, записывает SQLite и запускает evaluation.

Реальный build занимает примерно 30 секунд.

#### Вариант B — не ждать во время записи

Нажать `Load Latest`.

Что сказать:

> Индекс уже был построен реальной моделью. Сейчас я загружаю последний completed run из локальной SQLite-базы.

Для демонстрации результата достаточно варианта B, но желательно отдельно показать кнопку build и объяснить полный pipeline.

### Шаг 5. Показать объём corpus

В блоке `Latest completed index` показать строку:

```text
136 documents · 44791 words · ~179.2 pages
embeddinggemma · 768 dimensions · ~29.7 s
```

Числа могут немного измениться после новых коммитов — это нормально.

Что сказать:

> Требование 20–30 страниц выполнено с большим запасом. В контрольном запуске загружено 136 документов, около 44,8 тысячи слов, то есть примерно 179 страниц текста и кода.

### Шаг 6. Показать общее сравнение стратегий

В таблице `Latest completed index` показать строки Fixed и Structural.

Контрольный результат:

| Метрика | Fixed | Structural |
|---|---:|---:|
| Chunks | 303 | 1151 |
| Mean words | 169,9 | 39,0 |
| Recall@3 | 0,500 | 0,125 |
| MRR | 0,334 | 0,256 |

Что сказать:

> Fixed-size создаёт меньше крупных чанков предсказуемого размера. Structural создаёт больше небольших чанков, потому что сохраняет отдельные headings, types, extensions и functions. Recall@3 и MRR рассчитаны по тестовым вопросам к коду проекта. На этом evaluation-наборе fixed baseline оказался сильнее, хотя structural лучше сохраняет логические границы.

Важно: не говорить, что fixed всегда лучше. Результат относится именно к текущему corpus, модели и evaluation-набору.

### Шаг 7. Наглядно сравнить один файл

В `Side-by-side chunking comparison` выбрать:

```text
AIAdvent/App/AIAdventModel.swift
```

Для него контрольный результат:

```text
1 fixed chunk / 4 structural chunks
```

Слева показать Fixed-size:

- один chunk;
- 114 слов;
- offsets `[0, 860)`;
- внутри сразу enum, extension и Pricing.

Справа показать Structure-aware:

- chunk 1 — import/header;
- chunk 2 — `enum AIAdventModel`;
- chunk 3 — `extension AIAdventModel`;
- chunk 4 — `struct Pricing`.

Что сказать:

> Здесь обе колонки показывают один и тот же файл. Fixed-size рассматривает его как одно окно, потому что файл меньше 220 слов. Structure-aware находит естественные Swift declarations и создаёт отдельные chunks для enum, extension и struct. Поэтому здесь особенно хорошо видна разница подходов.

Показать у одного чанка:

- `section`;
- word/char count;
- offsets;
- `chunk_id`;
- текст.

Это одновременно демонстрирует обязательные metadata.

### Шаг 8. Объяснить offsets

В UI offsets показываются как полуинтервалы:

```text
[start, end)
```

Если между structural chunks виден небольшой gap, например `[0, 27)` и `[29, 61)`, то символы 27–28 — пробелы или `\n\n`, удалённые с краёв chunk text. Содержательный текст не потерян.

У обычных structural sections overlap нет. Overlap 30 слов применяется только при дополнительном разбиении секции, которая превышает structural max.

### Шаг 9. Доказать, что индекс действительно локальный

Перейти в Terminal.

Показать generated-файлы:

```bash
ls -lh MCPServer/output/document-index
```

Ожидаются:

```text
aiadvent-index.sqlite3
chunking-comparison.md
index-manifest.json
chunks-preview.jsonl
```

Что сказать:

> Основной индекс — обычный локальный SQLite-файл. Рядом находятся воспроизводимый manifest, preview чанков и Markdown-отчёт сравнения.

### Шаг 10. Показать таблицы SQLite

Команда:

```bash
sqlite3 MCPServer/output/document-index/aiadvent-index.sqlite3 ".tables"
```

Ожидаемый результат:

```text
chunks  documents  embeddings  index_runs
```

Что сказать:

> `documents` хранит исходные документы, `chunks` — текст и metadata, `embeddings` — vectors, `index_runs` — параметры и статус каждого запуска.

### Шаг 11. Проверить две стратегии

Скопировать команду целиком:

```bash
sqlite3 -header -column \
  MCPServer/output/document-index/aiadvent-index.sqlite3 \
  "SELECT strategy,
          COUNT(*) AS chunks,
          ROUND(AVG(word_count), 1) AS avg_words,
          MIN(word_count) AS min_words,
          MAX(word_count) AS max_words
   FROM chunks
   WHERE run_id = (
       SELECT run_id FROM index_runs
       WHERE status = 'completed'
       ORDER BY completed_at DESC LIMIT 1
   )
   GROUP BY strategy;"
```

Что сказать:

> Обе стратегии сохранены в одной базе и различаются полем strategy. Они относятся к одному completed run и одному snapshot corpus.

### Шаг 12. Проверить обязательные metadata

```bash
sqlite3 -header -column \
  MCPServer/output/document-index/aiadvent-index.sqlite3 \
  "SELECT chunk_id,
          strategy,
          source,
          file_name,
          title,
          section,
          chunk_index,
          start_offset,
          end_offset,
          word_count
   FROM chunks
   WHERE run_id = (
       SELECT run_id FROM index_runs
       WHERE status = 'completed'
       ORDER BY completed_at DESC LIMIT 1
   )
   LIMIT 8;"
```

В кадре должны быть видны:

- `chunk_id`;
- `strategy`;
- `source`;
- `file_name`;
- `title`;
- `section`.

Что сказать:

> Это обязательные метаданные задания. Дополнительно сохраняются offsets, порядковый номер, размер, тип документа, page number для PDF и SHA-256 исходного содержимого.

### Шаг 13. Доказать наличие embeddings

```bash
sqlite3 -header -column \
  MCPServer/output/document-index/aiadvent-index.sqlite3 \
  "SELECT COUNT(*) AS embeddings,
          MIN(dimension) AS min_dimension,
          MAX(dimension) AS max_dimension,
          MIN(LENGTH(vector_blob)) AS min_vector_bytes,
          MAX(LENGTH(vector_blob)) AS max_vector_bytes
   FROM embeddings
   WHERE run_id = (
       SELECT run_id FROM index_runs
       WHERE status = 'completed'
       ORDER BY completed_at DESC LIMIT 1
   );"
```

Для `embeddinggemma` ожидается:

```text
dimension: 768
vector bytes: 3072
```

Почему 3072 bytes:

```text
768 Float32 × 4 bytes = 3072 bytes
```

Что сказать:

> Каждый vector имеет 768 измерений и хранится компактным Float32 BLOB. Размер одного vector — 3072 bytes.

### Шаг 14. Проверить, что нет chunks без embedding

```bash
sqlite3 -header -column \
  MCPServer/output/document-index/aiadvent-index.sqlite3 \
  "SELECT COUNT(*) AS chunks_without_embedding
   FROM chunks c
   LEFT JOIN embeddings e
     ON e.run_id = c.run_id
    AND e.chunk_id = c.chunk_id
   WHERE c.run_id = (
       SELECT run_id FROM index_runs
       WHERE status = 'completed'
       ORDER BY completed_at DESC LIMIT 1
   )
   AND e.chunk_id IS NULL;"
```

Ожидаемый результат:

```text
chunks_without_embedding = 0
```

Это ключевое доказательство целостности индекса.

### Шаг 15. Показать модель и completed run

```bash
sqlite3 -header -column \
  MCPServer/output/document-index/aiadvent-index.sqlite3 \
  "SELECT run_id,
          status,
          embedding_provider,
          embedding_model,
          embedding_dimension,
          started_at,
          completed_at
   FROM index_runs
   ORDER BY started_at DESC
   LIMIT 3;"
```

Что сказать:

> Готовым считается только run со статусом completed. Failed или cancelled run не становится активным индексом. Здесь также зафиксированы provider, model и dimension.

### Шаг 16. Открыть comparison report

```bash
open MCPServer/output/document-index/chunking-comparison.md
```

Либо нажать `Show artifacts in Finder` и открыть файл вручную.

Показать разделы:

- `Corpus и индекс`;
- `Сводная таблица`;
- `Retrieval evaluation`;
- `Side-by-side примеры`;
- `Вывод`.

Что сказать:

> Отчёт генерируется автоматически для каждого build. Он сравнивает distribution размеров, объём overlap, число sections, Recall@3, MRR, top-1 accuracy и реальные примеры чанков.

### Шаг 17. Финальный вывод

Готовый текст:

> В результате получен локальный SQLite-индекс реального корпуса AIAdvent. Для каждого документа построены fixed и structural chunks с детерминированными IDs и полными метаданными. Все chunks имеют локальные embeddings модели embeddinggemma. Стратегии сравниваются визуально на одном source-файле и количественно через статистику, Recall@3 и MRR. Индекс готов для следующего этапа RAG — semantic retrieval и добавления найденного контекста в запрос модели.

## Короткий вариант скринкаста на 3 минуты

Если времени мало:

1. Показать настройки и `Load Latest`.
2. Показать corpus size и общую таблицу Fixed/Structural.
3. Выбрать `AIAdventModel.swift` и показать 1 fixed против 4 structural chunks.
4. В Terminal выполнить `.tables`.
5. Показать metadata query.
6. Показать embeddings count/dimension/vector bytes.
7. Показать `chunks_without_embedding = 0`.
8. Открыть `chunking-comparison.md` и закончить выводом.

## Соответствие требованиям задания

| Требование | Что показать |
|---|---|
| 20–30 страниц или эквивалент | `~179 pages` в UI |
| Разбиение на chunks | Side-by-side columns и таблица `chunks` |
| Fixed-size стратегия | Левая колонка, size 220, overlap 40 |
| Structural стратегия | Правая колонка с enum/extension/struct sections |
| Embeddings | `embeddings`, dimension 768, vector BLOB 3072 bytes |
| Локальный индекс | Файл `aiadvent-index.sqlite3` |
| `source` | SQL metadata query |
| `title/file` | SQL metadata query |
| `section` | UI cards и SQL metadata query |
| `chunk_id` | UI cards и SQL metadata query |
| Сравнение стратегий | UI metrics, side-by-side и `chunking-comparison.md` |

## Частые проблемы перед записью

### `.venv/bin/uv: no such file or directory`

Команда запущена не из `MCPServer`.

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
```

### Document Index показывает ошибку соединения

Проверить порт 8003:

```bash
lsof -nP -iTCP:8003 -sTCP:LISTEN
```

### `embeddinggemma` не найдена

```bash
ollama pull embeddinggemma
```

### После обновления кода виден старый интерфейс

Остановить текущий Run в Xcode и снова запустить `AIAdventMac`.

### `Load Latest` ничего не показывает

Сначала построить индекс через `Build both indexes` либо CLI:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/MCPServer
.venv/bin/uv run aiadvent-build-index ..
```

