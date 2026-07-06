# AI Advent — День 24: цитаты, источники и защита от выдуманных ответов

В День 24 режим RAG получил проверяемый формат ответа и обязательный отказ при слабом контексте.

```text
вопрос
→ переформулирование для поиска
→ поиск 12 фрагментов
→ порог сходства 0,40
→ повторная сортировка
→ 4 итоговых фрагмента
→ ответ с номерами источников
→ проверка цитат
→ готовый ответ или «не знаю»
```

День 21 отвечает за локальный индекс, День 22 — за первый RAG-запрос, День 23 — за фильтрацию и повторную сортировку, День 24 — за доказуемость ответа.

## Режимы агента

- `Without RAG` — запрос сразу отправляется в OpenAI;
- `Basic RAG` — четыре ближайших фрагмента без дополнительной фильтрации;
- `Enhanced RAG` — переформулирование вопроса, расширенный поиск, порог и повторная сортировка;
- `Grounded RAG` — поиск из Дня 23 плюс обязательная проверка источников и дословных цитат.

Предыдущие режимы сохранены, поэтому задания Дней 22 и 23 по-прежнему можно показать отдельно.

## Формат проверенного ответа

```text
Ответ

Факт, подтверждённый найденным фрагментом [S1].

Источники

- [S1] source — section, chunk_id

Цитаты

> [S1] Дословный фрагмент из найденного чанка.
```

Для каждого использованного фрагмента приложение выводит:

- путь к исходному файлу — `source`;
- раздел документа — `section`;
- устойчивый идентификатор фрагмента — `chunk_id`;
- дословную цитату;
- номер `[S1]`, связывающий утверждение, источник и цитату.

## Почему одного указания в промпте недостаточно

Модель может забыть список источников, изменить цитату или сослаться на несуществующий номер. Поэтому приложение не доверяет готовому тексту без проверки.

Модель возвращает внутренний JSON:

```json
{
  "answer": "Ответ с указанием [S1].",
  "evidence": [
    {
      "citation": "S1",
      "quote": "Точная подстрока найденного чанка"
    }
  ]
}
```

После этого приложение проверяет:

1. ответ не пустой;
2. в ответе есть номера `[S1]`, `[S2]`;
3. каждый номер существует среди итоговых результатов поиска;
4. каждый номер присутствует и в ответе, и в списке доказательств;
5. цитата дословно входит в текст соответствующего чанка;
6. `source`, `section` и `chunk_id` берутся из результата поиска, а не из текста модели.

При ошибке модель получает одну попытку исправить формат. Если повторная проверка не проходит, приложение не показывает непроверенный ответ.

## Правило «не знаю»

До генерации ответа приложение проверяет итоговые фрагменты:

```text
есть хотя бы один фрагмент
и его similarity_score ≥ установленного порога
```

Если условие не выполнено, запрос на генерацию ответа не отправляется. Агент возвращает фиксированное сообщение:

> Не знаю: в найденных фрагментах недостаточно релевантной информации. Уточните вопрос или укажите нужный файл или раздел.

По умолчанию используется порог `0,40`. Для наглядной отрицательной проверки окно оценки использует отдельный порог `0,80` и вопрос, не относящийся к проекту.

## Откуда берутся источники

Indexing MCP возвращает для каждого найденного фрагмента:

```text
rank
similarity_score
source
section
chunk_id
text
```

`Grounded RAG` использует улучшенный поиск Дня 23:

```text
Candidates before: 12
Top-K after: 4
Similarity threshold: 0.40
```

Список источников в финальном ответе строит Swift-клиент по проверенным результатам поиска. Модель не может самостоятельно подменить путь, раздел или идентификатор чанка.

## Проверка 10 вопросов

Кнопка `Open citation check` открывает окно `Citation Verification`.

Для каждого из 10 контрольных вопросов выполняются:

1. переформулирование вопроса;
2. поиск, фильтрация и повторная сортировка;
3. генерация ответа с доказательствами;
4. локальная проверка источников и дословных цитат;
5. отдельная смысловая проверка ответа только по цитатам;
6. сравнение с ожидаемым ответом и ожидаемыми файлами.

Окно показывает:

- `Sources` — заполнены ли `source`, `section` и `chunk_id`;
- `Quotes` — есть ли цитаты;
- `Exact` — найдены ли цитаты дословно в чанках;
- `Inline` — присутствуют ли номера источников в ответе;
- `Supported` — подтверждается ли смысл ответа цитатами;
- `Correct` — совпадает ли ответ с ожиданием;
- `Expected sources` — использованы ли ожидаемые файлы;
- `Refusals` — сколько обычных контрольных вопросов получили отказ.

После основных вопросов выполняется отдельная проверка слабого контекста. Итоги можно сохранить кнопкой `Export Markdown`.

Контрольный набор находится в [RAGEvaluationModels.swift](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent/Mac/RAGEvaluationModels.swift).

## Интерфейс macOS

В левой панели:

1. выбрать `Grounded RAG`;
2. выбрать `Fixed-size`;
3. установить `Candidates before: 12`;
4. установить `Top-K after: 4`;
5. установить `Similarity ≥ 0.40`.

После отправки вопроса прокрутить левую панель вниз:

- ниже раздела `MCP` появится `Last Retrieval`;
- под ним появится `Grounding Check`;
- `Validated` означает, что все показанные цитаты прошли проверку;
- `Не знаю` означает, что контекст не прошёл порог либо ответ модели не прошёл повторную проверку.

У `Last Retrieval` нет отдельной кнопки: раздел появляется только после RAG-запроса.

## Запуск

### 1. Ollama

```bash
brew services start ollama
ollama pull embeddinggemma
```

### 2. Четыре MCP-сервера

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

Порты: `8000`, `8001`, `8002`, `8003`.

### 3. Приложение

```bash
open /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/AIAdvent.xcodeproj
```

Выбрать схему `AIAdventMac`, ввести OpenAI API key и модель `Simple`.

## Быстрая демонстрация

1. Выбрать `Grounded RAG` и настройки `12 / 4 / 0.40`.
2. Спросить: «Какие локальные MCP-серверы регистрирует macOS-приложение и на каких портах?»
3. Показать ответ, список источников и дословные цитаты.
4. Прокрутить левую панель до `Last Retrieval` и `Grounding Check`.
5. Для отрицательного примера временно установить порог `0.80` и спросить про расчёт посадочной траектории корабля на Марс.
6. Показать сообщение «Не знаю».
7. Вернуть порог `0.40`, открыть `Open citation check` и показать итоги 10 вопросов.

Полный сценарий: [CITATION_SCREENCAST.md](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/CITATION_SCREENCAST.md).

## Проверки

Проверка валидатора без сети:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcrun swiftc \
  AIAdvent/App/RAGModels.swift \
  AIAdvent/App/GroundedRAG.swift \
  MCPServer/tests/GroundedRAGValidationSmoke.swift \
  -o /tmp/aiadvent-grounded-rag-smoke
/tmp/aiadvent-grounded-rag-smoke
```

Python-тесты:

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest -q
```

Сборка macOS:

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild -quiet \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Проверка четырёх серверов:

```bash
cd MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Все сценарии: [CITATION_TEST_CASES.md](/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/CITATION_TEST_CASES.md).

## Основные файлы

```text
AIAdvent/App/RAGModels.swift
AIAdvent/App/GroundedRAG.swift
AIAdvent/App/GroundedRAGAnswerGenerator.swift
AIAdvent/App/Agent.swift
AIAdvent/Mac/RAGRetrievalClient.swift
AIAdvent/Mac/CitationEvaluationView.swift
MCPServer/tests/GroundedRAGValidationSmoke.swift
```
