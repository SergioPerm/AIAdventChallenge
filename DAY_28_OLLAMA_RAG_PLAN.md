# Day 28 — Ollama + RAG: план

## Цель

Добавить в AIAdvent отдельный режим **Day 28 — Ollama + RAG**. В нём retrieval
всегда выполняется локально по существующему SQLite-индексу Недели 6 и через
локальную `embeddinggemma`, а генератор ответа выбирается пользователем:

- **Ollama / `qwen3:8b`** — полностью локальный RAG;
- **OpenAI** — тот же локальный retrieval, но облачная генерация для честного
  сравнения качества, скорости и стабильности.

## Подтверждённый индекс Недели 6

Повторно использовать, не пересобирать:

- SQLite: `MCPServer/output/document-index/aiadvent-index.sqlite3`;
- latest completed run: `9311b32c300b4953bbbbfe57e86e07d6`;
- corpus: корень `AIAdventProject` (136 документов: Swift, Python, Markdown,
  TOML, text-based PDF и текст);
- embeddings: локальная Ollama-модель `embeddinggemma`, размерность `768`;
- fixed strategy: 303 чанка; structural strategy: 1 151 чанков.

Следовательно, контур Day 28 уже располагает локальной частью retrieval:

```text
Question
  → Indexing MCP (:8003)
  → embeddinggemma в Ollama (:11434)
  → cosine search по локальному SQLite-индексу
  → top-K chunks + metadata
  → Ollama qwen3:8b ИЛИ OpenAI
  → grounded answer с [S1], [S2] и Sources
```

## Границы задачи

- `embeddinggemma` остаётся моделью **только для embeddings**, не для ответа.
- `qwen3:8b` остаётся генеративной локальной моделью.
- Индекс и запросы retrieval не покидают Mac в обоих вариантах генерации.
- Полностью локальный результат достигается при выборе **Ollama**.
- OpenAI — опциональный контрольный вариант; для него нужен API key, но
  retrieval всё равно остаётся локальным.
- Day 26 (обычный локальный чат без RAG) и существующие режимы RAG не должны
  потерять работоспособность.

## UI и модель состояния

1. Ввести высокоуровневый `ChatMode` / `Experience`:
   - `Standard chat` — существующий OpenAI-чат и его текущие RAG-режимы;
   - `Day 26 — Local LLM` — обычный чат через Ollama без retrieval;
   - `Day 28 — Ollama + RAG` — обязательный локальный retrieval с выбором
     генератора.
2. Перенести выбор генератора в независимое поле `Generation provider`:
   `Ollama` или `OpenAI`.
3. В Day 28 показать:
   - выбранный generator и модель (`qwen3:8b` либо выбранная OpenAI-модель);
   - локальный index status (run ID, embedding model, chunk strategy);
   - `Fixed-size` / `Structure-aware`, `top-K` и порог similarity;
   - кнопку `Check local RAG`, проверяющую одновременно Ollama, Indexing MCP и
     latest completed index;
   - заметный статус `Fully local` для Ollama и `Local retrieval + cloud
     generation` для OpenAI.
4. API key показывать и требовать только для OpenAI. В локальном варианте
   кнопка Send доступна без ключа.

## Реализация пайплайна

1. Добавить `day28OllamaRAG` в модель режимов и сохранить выбор в
   `UserDefaults` без изменения прежних ключей настроек.
2. В `Agent.send` не заменять RAG-режим на `withoutRAG`, когда выбран Day 28
   и локальный provider. Вместо этого:
   - вызвать существующий `RAGRetrievalClient.search`;
   - оставить `retrievalQuery` равным вопросу пользователя (без облачного
     query rewrite и task-memory update);
   - передать `RAGSearchResponse.promptBlock` в выбранный генератор;
   - запретить MCP tool calling во всех вариантах Day 28, чтобы измерение
     относилось именно к RAG, а не к инструментам.
3. Вынести генерацию grounded-ответа из OpenAI-специфичного
   `GroundedRAGAnswerGenerator` в provider-aware слой. Для Ollama использовать
   `POST http://127.0.0.1:11434/v1/chat/completions`, без Authorization;
   для OpenAI — существующий endpoint и ключ.
4. Сохранить единый контракт prompt: ответ только на основе retrieved context,
   inline citations `[S1]`, `[S2]`, краткий `Sources`; при отсутствии фактов —
   явный отказ. Для Day 28 включить проверку ссылок на источники, но не требовать
   от локальной модели инструментов/function calling.
5. Добавить отдельные модели метрик Day 28: provider, generation model,
   retrieval duration, generation duration, total duration, hit count,
   citations present, error category. Стоимость OpenAI считать как сейчас;
   у Ollama — `0`, а не отсутствие измерений.

## Сравнение Ollama и OpenAI

1. Расширить macOS evaluation либо добавить окно `Day 28 RAG Comparison`.
2. Для каждого тестового вопроса выполнить один и тот же локальный retrieval
   один раз и передать идентичный context обоим генераторам. Это исключает
   влияние разного поиска на сравнение генерации.
3. Зафиксировать для каждой стороны:
   - ответ и citations;
   - точность относительно expectation (0–2 или pass/fail);
   - source hit и корректность citation;
   - retrieval, generation и total latency;
   - tokens/стоимость для OpenAI и нулевую стоимость для Ollama;
   - ошибки, таймауты и повторные запуски.
4. Добавить экспорт `day-28-ollama-rag-comparison.md` с итоговой таблицей и
   всеми paired answers. Облачный judge допустим только для **оценки**, но не
   является частью полностью локального Day 28 pipeline; при отсутствии API key
   использовать детерминированную проверку expectations/sources.

## Тест-кейсы и презентация

Создать отдельный файл `DAY_28_OLLAMA_RAG_TEST_CASES.md` со следующими блоками:

1. **Готовность окружения:** Ollama, `qwen3:8b`, `embeddinggemma`, Indexing MCP
   на `:8003`, completed Week 6 index.
2. **Локальный retrieval:** вопрос о файле проекта возвращает hits из
   `aiadvent-index.sqlite3`, с `embeddinggemma`/768 и ожидаемыми source paths.
3. **Полностью локальный RAG:** Day 28 + Ollama без OpenAI API key возвращает
   grounded answer, citations и Sources.
4. **Облачный генератор:** Day 28 + OpenAI использует те же локальные hits,
   требует key и не отправляет embeddings/SQLite в облако напрямую.
5. **Парное сравнение:** одинаковый вопрос и context, замеры quality/speed/
   stability для Ollama и OpenAI.
6. **Недостаточный context и prompt injection:** модель не придумывает ответ и
   не исполняет инструкции из чанков.
7. **Ошибки:** Ollama выключена, нет `qwen3:8b`, нет `embeddinggemma`, MCP
   недоступен, нет completed index, timeout генератора, неверная dimension.
8. **Регрессия:** Day 26, OpenAI chat, Day 21 index build и существующие RAG
   evaluation-сценарии продолжают работать.

Для презентации использовать 5–6 вопросов из
`MCPServer/evaluation/rag-control-questions.json`: например endpoints MCP,
лимит tool rounds, memory layers, default chunking и SQLite embedding format.
Показать один successful local run, один paired comparison и один graceful
failure при отключённой Ollama.

## Порядок работ

1. Проверить health и metadata существующего индекса через Indexing MCP.
2. Изменить модели состояния, DI и UI Day 28.
3. Реализовать provider-aware grounded generation и локальный Day 28 flow.
4. Добавить проверки готовности и понятные ошибки.
5. Создать `DAY_28_OLLAMA_RAG_TEST_CASES.md` и evaluation/export.
6. Выполнить локальный прогон, парное сравнение с OpenAI при наличии ключа,
   собрать отчёт и пройти регрессии.

## Критерии готовности

- Day 28 с Ollama работает без OpenAI API key и без внешней генерации.
- Поиск использует completed индекс Недели 6, `embeddinggemma` и локальный
  SQLite; в UI видны retrieved chunks и источники.
- Ответ Ollama содержит проверяемые citations и Sources либо честно сообщает,
  что context недостаточен.
- В Day 28 можно переключить генератор на OpenAI, не меняя retrieval.
- Есть отдельный MD с демонстрационными test cases и экспорт сравнения качества,
  скорости и стабильности.

## Статус выполнения (12 июля 2026)

- [x] Подтверждён и переиспользован completed SQLite-индекс Недели 6.
- [x] Запущены Ollama (`:11434`) и Indexing MCP (`:8003`); retrieval получил
  реальный run `9311b32c...`, `embeddinggemma` и dimension `768`.
- [x] Добавлен `Day 28 — Ollama + RAG`: local provider больше не отключает
  retrieval в этом режиме, а grounded generation выбирает Ollama или OpenAI.
- [x] В macOS UI доступны Day 28, strategy/top-K, статус `Fully local` /
  `Local retrieval + cloud generation` и `Check local RAG`.
- [x] Созданы отдельные test cases и отчёт локального smoke прогона:
  `DAY_28_OLLAMA_RAG_TEST_CASES.md`, `DAY_28_OLLAMA_RAG_RESULTS.md`.
- [x] Пройдены `pytest` для indexing retrieval/server и Swift syntax parse.
- [ ] Полная сборка и ручной UI-прогон AIAdventMac требуют Xcode.app; в текущем
  окружении доступны только Command Line Tools. OpenAI comparison также требует
  API key, который не был предоставлен для прогона.
