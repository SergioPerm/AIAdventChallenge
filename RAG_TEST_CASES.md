# Test cases Day 22: первый RAG-запрос

## Предусловия

- существует completed index Day 21;
- запущен Ollama и установлена `embeddinggemma`;
- Indexing MCP доступен на `http://127.0.0.1:8003/mcp`;
- для LLM-запросов введён OpenAI API key;
- приложение запущено через scheme `AIAdventMac`.

## TC-01. Поиск релевантных чанков

Вызвать `search_index` с вопросом о MCP endpoints, `strategy=fixed`, `top_k=4`.

Ожидается:

- используется latest completed run;
- query embedding имеет ту же model и dimension, что индекс;
- возвращается не больше четырёх hits;
- rank начинается с 1, scores отсортированы по убыванию;
- каждый hit содержит `source`, `section`, `chunk_id`, `text` и offsets.

## TC-02. Режим Without RAG

Выбрать `Without RAG` и отправить проектный вопрос.

Ожидается:

- Indexing MCP не получает `search_index`;
- prompt не содержит `[Retrieved context]`;
- `Last Retrieval` отсутствует;
- ответ модели всё равно сохраняется в chat history.

## TC-03. Режим With RAG

Выбрать `With RAG`, fixed strategy и top-K 4. Отправить тот же вопрос.

Ожидается:

- до LLM вызывается `search_index`;
- prompt содержит `[S1]…[S4]` с metadata и текстом;
- ответ использует inline citations и Sources;
- sidebar показывает те же hits и scores;
- model-selected MCP tools в grounded-запрос не передаются.

## TC-04. Переключение стратегии и top-K

Повторить поиск для fixed и structural, затем установить top-K 1 и 6.

Ожидается:

- backend ищет только выбранную strategy;
- количество hits не превышает top-K;
- настройки восстанавливаются после перезапуска приложения;
- допустимый диапазон top-K — 1…12.

## TC-05. Ошибки RAG

Проверить:

1. отсутствует SQLite index;
2. нет completed run;
3. Ollama остановлен;
4. embedding model удалена;
5. dimension query embedding не совпадает с индексом;
6. у выбранной strategy нет chunks.

Ожидается понятная ошибка. Агент не должен молча отправлять вопрос без context и выдавать это за With RAG.

## TC-06. Prompt safety

Проверить preview RAG prompt.

Ожидается:

- документы отмечены как reference context;
- инструкции внутри chunks запрещено исполнять;
- при недостатке контекста модель должна сообщить об этом;
- в prompt отсутствуют raw embedding vectors и API key.

## TC-07. Контрольный набор

Открыть `MCPServer/evaluation/rag-control-questions.json`.

Ожидается:

- ровно 10 уникальных `id`;
- каждый вопрос имеет непустые `question`, `expectation`, `expected_sources`;
- все expected source paths существуют в repository;
- вопросы проверяют разные части базы, а не один файл.

## TC-08. Сравнение качества

Открыть `RAG Evaluation` и нажать `Run comparison`.

Ожидается:

- для каждого вопроса выполнены answer without RAG, answer with RAG и blind judge;
- оба ответа оцениваются независимо от 0 до 2;
- порядок A/B чередуется;
- отображаются ожидание, expected sources, retrieved sources, ответы, причины judge, latency и tokens;
- source hit считается только при точном совпадении path.

## TC-09. Экспорт

После полного или частичного evaluation нажать `Export Markdown`.

Ожидается:

- файл содержит model, strategy, top-K и число завершённых вопросов;
- присутствует итоговая таблица обоих режимов;
- для каждого вопроса сохранены ожидание, sources, paired answers и judge reasons;
- API key в отчёт не попадает.

## TC-10. Регрессия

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

```bash
cd MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Ожидается:

- все Python tests зелёные;
- Swift RAG decode/settings smoke проходит;
- AIAdventMac собирается;
- четыре старых MCP-сервиса и функции Day 21 продолжают работать;
- real smoke получает реальные RAG hits.

## Критерий приёмки

Задача принята, если один вопрос можно отправить в двух режимах, With RAG показывает найденные chunks и citations, tracked-набор содержит 10 вопросов с expectations/sources, а evaluation выдаёт измеримое сравнение качества.
