# Day 28 — Ollama + RAG: результат локального прогона

Дата: 12 июля 2026. Конфигурация: MacBook Pro M4 Pro, Ollama `0.31.1`,
`embeddinggemma:latest` для retrieval и `qwen3:8b` для генерации.

## Использованный индекс Недели 6

- SQLite: `MCPServer/output/document-index/aiadvent-index.sqlite3`;
- completed run: `9311b32c300b4953bbbbfe57e86e07d6`;
- corpus: AIAdventProject;
- embedding model: `embeddinggemma`, dimension `768`;
- стратегия прогона: fixed, candidate-K `4`, top-K `4`, threshold `-1` для
  диагностического smoke test.

## Подтверждение локального retrieval

Indexing MCP был запущен на `http://127.0.0.1:8003/mcp`. Вызов
`search_index` для вопроса о зарегистрированных MCP-серверах вернул:

- тот же completed run `9311b32c...`;
- `embedding_model = embeddinggemma`;
- `embedding_dimension = 768`;
- четыре отсортированных по score локальных chunks.

Запрос completion был направлен в
`http://127.0.0.1:11434/v1/chat/completions` с моделью `qwen3:8b` и context из
полученных chunks. HTTP API вернул `200` и JSON с ответом и evidence. После
repair-подсказки модель добавила inline citations `[S1]`, `[S2]`, `[S3]` и
точные quotes из context — контракт `GroundedRAGValidator` совместим с Ollama.

## Оценка

| Характеристика | Полностью локальный Day 28 |
| --- | --- |
| Retrieval | локальный Indexing MCP + `embeddinggemma` + SQLite cosine search |
| Generation | локальная `qwen3:8b` через Ollama |
| Сеть для pipeline | только localhost (`:8003`, `:11434`) |
| API key | не требуется |
| Стоимость генерации | 0 |
| Качество | модель вернула структурированный ответ по retrieved context; citation repair необходим и предусмотрен pipeline |
| Стабильность | Ollama, embedding endpoint, completed index и Indexing MCP отвечали успешно в smoke test |

## OpenAI comparison

OpenAI API key для этого прогона не предоставлен, поэтому облачная колонка не
запускалась. Day 28 позволяет выбрать OpenAI как генератор с тем же локальным
retrieval/context; парный сценарий, метрики и критерии находятся в
`DAY_28_OLLAMA_RAG_TEST_CASES.md`, TC-07.

## Итог

RAG pipeline работает полностью локально: вопрос получает embedding через
`embeddinggemma`, ищется в SQLite-индексе Недели 6, а `qwen3:8b` генерирует
grounded-ответ по найденным chunks. Облачный provider является необязательным
сравнительным вариантом и не нужен для локального режима.
