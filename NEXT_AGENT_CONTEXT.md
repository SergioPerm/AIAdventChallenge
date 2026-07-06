# Handoff context

Актуально на 5 июля 2026 года, timezone Asia/Nicosia.

## Репозиторий

```text
Workspace: /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
Branch: task/day24
Base commit: 7ae8450 Day 23 done
```

Изменения Дня 24 пока находятся в рабочем дереве. Не откатывать пользовательские изменения и предыдущие задания.

## Текущая задача

День 24: обязательные источники и дословные цитаты в RAG-ответе, проверка на 10 вопросах и ответ «не знаю» при слабом контексте.

Пользователь также ожидает:

- новый README для ветки;
- подробный сценарий скринкаста;
- понятные действия в интерфейсе;
- сохранение режимов Дней 22 и 23.

## Реализовано

### Новый режим

В `RAGMode` добавлен `Grounded RAG`.

Он использует:

```text
переформулирование вопроса
→ enhanced retrieval
→ candidate K 12
→ threshold 0.40
→ final top-K 4
→ проверяемый ответ
```

Старые режимы `Without RAG`, `Basic RAG`, `Enhanced RAG` сохранены.

### Контракт ответа

Файлы:

```text
AIAdvent/App/GroundedRAG.swift
AIAdvent/App/GroundedRAGAnswerGenerator.swift
```

Модель возвращает JSON с `answer` и `evidence`. Валидатор проверяет:

- непустой ответ;
- наличие inline-ссылок `[S1]`;
- существование номера среди retrieval hits;
- совпадение номеров ответа и evidence;
- дословное присутствие quote в chunk text.

Финальный список источников строится на стороне Swift из проверенных hits и содержит:

```text
source
section
chunk_id
quote
```

При первой ошибке выполняется одна попытка исправления. После второй ошибки непроверенный ответ не показывается.

### Режим «не знаю»

До генерации вызывается `GroundedRAGValidator.hasSufficientContext`.

Если нет hit с `similarity_score >= threshold`, генерация ответа не вызывается и возвращается фиксированный русский текст с просьбой уточнить вопрос.

### Основной агент и интерфейс

`Agent` хранит `lastGroundedAnswer` и использует отдельный генератор только для `Grounded RAG`.

В левой панели:

- `Grounded RAG` использует настройки enhanced retrieval;
- добавлена кнопка `Open citation check`;
- после ответа появляется `Grounding Check` со статусом `Validated` или `Не знаю`.

`Last Retrieval` по-прежнему появляется автоматически после запроса. Чтобы открыть его, нужно прокрутить вниз левую панель ниже `MCP`; отдельной кнопки нет.

### Проверка 10 вопросов

Файл:

```text
AIAdvent/Mac/CitationEvaluationView.swift
```

Окно `Citation Verification` проверяет на существующих 10 вопросах:

- source + section + chunk_id;
- наличие quote;
- точное присутствие quote в чанке;
- inline citation;
- смысловую поддержку ответа цитатами;
- правильность относительно expectation;
- expected source coverage.

После 10 вопросов выполняется отдельная отрицательная проверка с threshold `0.80`, которая должна вернуть «не знаю».

Результат экспортируется в Markdown.

### Документация

```text
README.md
CITATION_TEST_CASES.md
CITATION_SCREENCAST.md
```

Сценарий скринкаста написан по-русски. Английские слова оставлены только как точные названия элементов интерфейса, кода и полей задания.

## Проверки

Добавлен детерминированный smoke test:

```text
MCPServer/tests/GroundedRAGValidationSmoke.swift
```

Он проверяет:

- корректный ответ;
- метаданные источника;
- точную цитату;
- отклонение придуманной цитаты;
- границы threshold;
- текст «не знаю».

Команда уже прошла:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/App/RAGModels.swift \
  AIAdvent/App/GroundedRAG.swift \
  MCPServer/tests/GroundedRAGValidationSmoke.swift \
  -o /tmp/aiadvent-grounded-rag-smoke
/tmp/aiadvent-grounded-rag-smoke
```

Результат: `Grounded RAG validation smoke passed`.

macOS build после добавления всех новых Swift-файлов также прошёл.

Перед завершением нужно повторно выполнить полный набор:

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

Также проверить iOS build и `scripts/smoke_multi_server.py`.

## Неочевидные детали

- OpenAI используется для переформулирования, генерации структурированного ответа и смысловой оценки.
- Ollama `embeddinggemma` используется только для локального поиска.
- Строгая проверка применяется только к `Grounded RAG`, чтобы демонстрации Дней 22 и 23 не изменились.
- В отрицательной проверке threshold `0.80` выбран специально для воспроизводимого отказа; обычное значение — `0.40`.
- Проверка 10 вопросов делает несколько OpenAI-вызовов и может идти долго. Для скринкаста её следует выполнить заранее.
- `MCPServer/output/` ignored by Git; локальный индекс не попадает в commit.
