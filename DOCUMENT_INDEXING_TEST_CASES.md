# Test cases Day 21: индексация документов

## Цель проверки

Подтвердить, что AIAdventMac строит локальный индекс реального набора документов, создаёт embeddings и метаданные, сохраняет обе стратегии chunking и выдаёт воспроизводимое сравнение.

## Предусловия

1. Установлены зависимости `MCPServer`.
2. Для реального прогона запущен Ollama и загружена модель:

   ```bash
   ollama serve
   ollama pull embeddinggemma
   ```

3. Запущен Indexing MCP на `http://127.0.0.1:8003/mcp`.
4. В качестве corpus выбран корень репозитория `AIAdventProject`.
5. Параметры по умолчанию:
   - fixed size: 220 слов;
   - fixed overlap: 40 слов;
   - structural max: 320 слов;
   - structural overlap при sub-split: 30 слов;
   - model: `embeddinggemma`.

## TC-01. Объём и состав корпуса

Шаги:

1. Открыть `Document Index` в AIAdventMac.
2. Выбрать корень `AIAdventProject`.
3. Запустить `Build both indexes`.

Ожидаемый результат:

- загружены `.md`, `.txt`, `.swift`, `.py` и text-based `.pdf`;
- `.git`, `.build`, `DerivedData`, `.venv`, `__pycache__`, generated output и бинарные файлы исключены;
- итоговый объём не меньше 20 страниц или 10 000 слов;
- для каждого пропущенного файла указана причина;
- build завершается без чтения файлов за пределами выбранного root.

## TC-02. Fixed-size chunking

Шаги:

1. В блоке `Side-by-side chunking comparison` выбрать один source-файл.
2. В левой колонке `Fixed-size` проверить несколько последовательных чанков.
3. Сопоставить конец первого чанка с началом второго по тексту и offsets.
4. Сравнить левую колонку с правой `Structure-aware` для того же файла.

Ожидаемый результат:

- непоследние чанки содержат не более 220 слов с допустимым сдвигом к границе предложения;
- соседние чанки имеют overlap около 40 слов;
- последний короткий chunk не потерян;
- chunk не пересекает границу файла;
- `strategy = fixed`.
- обе колонки относятся к одному и тому же выбранному source.

## TC-03. Structure-aware chunking

Шаги:

1. Открыть structural chunks для `MCP_ORCHESTRATION_PLAN.md`.
2. Открыть structural chunks для `AIAdvent/App/MCPToolService.swift`.
3. Открыть structural chunks для `MCPServer/src/research_mcp_server/server.py`.

Ожидаемый результат:

- Markdown разбит по `H1…H6`, а `section` содержит путь заголовков;
- Swift разбит по type/extension/function declarations;
- Python разбит по module/class/function declarations;
- заголовок или declaration сохранён в тексте чанка;
- секции больше 320 слов дополнительно разделены;
- chunk не объединяет разные файлы;
- `strategy = structural`.

## TC-04. Обязательные метаданные

Шаги:

1. Выбрать по три чанка каждой стратегии.
2. Проверить UI preview, JSONL preview и строки SQLite.

Ожидаемый результат для каждого чанка:

- непустые `chunk_id`, `source`, `file_name`, `title`, `section`;
- присутствуют `document_id`, `strategy`, `document_type`, `chunk_index`;
- присутствуют `start_offset`, `end_offset`, `word_count`, `char_count`;
- для PDF при наличии указан `page_number`;
- `chunk_id` уникален внутри run;
- повторный build неизменённого corpus с теми же параметрами создаёт те же `chunk_id`.

## TC-05. Embeddings

Шаги:

1. Выполнить реальный build через Ollama.
2. Проверить таблицу `embeddings`.
3. Декодировать несколько `vector_blob` как little-endian Float32.

Ожидаемый результат:

- каждый непустой chunk имеет ровно один embedding;
- все embeddings одного run имеют одинаковую dimension;
- vectors непустые и содержат не только нули;
- `embedding_model = embeddinggemma` записан в metadata запуска;
- количество embeddings равно количеству chunks;
- API key или содержимое vectors не попадает в логи.

## TC-06. Локальный SQLite-индекс

Шаги:

1. Открыть `MCPServer/output/document-index/aiadvent-index.sqlite3`.
2. Проверить таблицы `index_runs`, `documents`, `chunks`, `embeddings`.
3. Закрыть и повторно открыть базу.

Ожидаемый результат:

- обе стратегии находятся в одной базе и различаются полем `strategy`;
- foreign keys не нарушены;
- counts до и после reopen совпадают;
- контрольный Float32 vector проходит lossless round-trip;
- последний успешный run имеет `status = completed`;
- отменённый или упавший run не помечается completed.

Проверочные SQL-запросы:

```sql
SELECT strategy, COUNT(*) FROM chunks GROUP BY strategy;

SELECT COUNT(*) AS missing_embeddings
FROM chunks c
LEFT JOIN embeddings e
  ON e.run_id = c.run_id AND e.chunk_id = c.chunk_id
WHERE e.chunk_id IS NULL;

SELECT chunk_id, source, title, section, strategy, word_count
FROM chunks
ORDER BY strategy, source, chunk_index
LIMIT 20;
```

## TC-07. Сравнение стратегий

Шаги:

1. Открыть `chunking-comparison.md`.
2. Сопоставить значения отчёта с SQLite.

Ожидаемый результат:

- отчёт содержит counts, min/mean/median/p95/max размеров;
- указаны overlap overhead, build time и embedding time;
- приведены side-by-side примеры fixed/structural из одинаковых sources;
- присутствуют Recall@3, MRR и top-1 accuracy для обеих стратегий;
- есть краткий вывод о компромиссах, основанный на измерениях текущего run.

## TC-08. Retrieval-based evaluation

Проверить вопросы:

| Запрос | Ожидаемый source |
|---|---|
| Где регистрируются адреса MCP-серверов macOS-приложения? | `AIAdvent/Mac/AIAdventMacApp.swift` |
| Как qualified tool name связывается с сервером-владельцем? | `AIAdvent/App/MCPToolService.swift` |
| Как агент выполняет последовательные MCP tool calls? | `AIAdvent/App/Agent.swift` |
| Где описана схема слоёв памяти? | `AIAdvent/App/MemoryModels.swift` |
| Где сохраняются memory entries? | `AIAdvent/App/MemoryRepository.swift` |
| Как Python Research MCP выполняет Wikipedia search? | `MCPServer/src/research_mcp_server/server.py` |
| Где macOS показывает настройки memory layers? | `AIAdvent/Mac/AIAdventDesktopView.swift` |
| Где настраиваются Python package entry points? | `MCPServer/pyproject.toml` |

Ожидаемый результат:

- evaluation выполняется отдельно по `fixed` и `structural`;
- query и documents embedded одной моделью;
- для каждой стратегии рассчитаны Recall@3, MRR и top-1 accuracy;
- top results содержат source, section, chunk_id и score;
- отсутствие ожидаемого source считается ошибкой, а не пропускается.

## TC-09. Ошибки и атомарность

Сценарии:

1. Ollama не запущен.
2. Модель `embeddinggemma` не загружена.
3. Corpus folder не существует.
4. Corpus пустой.
5. PDF не имеет text layer.
6. Build отменён во время embedding.

Ожидаемый результат:

- UI показывает понятную причину и способ исправления;
- приложение не падает и main thread не блокируется;
- предыдущий completed index остаётся доступным;
- failed/cancelled run не становится активным;
- временные данные не выдаются как готовый индекс;
- отдельный нечитаемый документ не скрывает остальные результаты.

## TC-10. Регрессия и автоматические проверки

Команды:

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest
```

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Ожидаемый результат:

- unit tests loaders/chunkers/storage/evaluator проходят без Ollama через fake embedder;
- MCP tools/list и tools/call smoke tests проходят;
- все существующие Python tests остаются зелёными;
- `AIAdventMac` собирается;
- существующие Research, Documents и Workspace MCP не меняют поведение.

## Критерий приёмки

Задача принята, если TC-01…TC-10 выполнены, создан локальный SQLite index с реальными Ollama embeddings и полными metadata, а `chunking-comparison.md` содержит измеримое сравнение fixed и structural стратегий.
