# Day 26 — Local LLM: результат проверки

Дата проверки: 11 июля 2026. Машина: MacBook Pro с Apple M4 Pro,
24 GB unified memory. Использован локальный сервис Ollama `0.31.1` и чат-модель
`qwen3:8b` (5.2 GB). Существующая `embeddinggemma:latest` (621 MB) сохранена
для embedding/RAG и не использовалась для генерации ответов.

## Запуск

```bash
brew services start ollama
ollama pull qwen3:8b
ollama list
```

Проверка списка моделей через HTTP:

```bash
curl http://127.0.0.1:11434/api/tags
```

Ответ содержит `qwen3:8b` и `embeddinggemma:latest`, сервис слушает
`127.0.0.1:11434`.

## Три успешных запроса

| Сложность | Способ | Prompt | Результат |
| --- | --- | --- | --- |
| Простой факт | CLI | `Какая столица Франции? Ответь одним словом.` | `Париж` |
| Рассуждение | HTTP API | `Вычисли 17 × 24 и кратко покажи ход вычисления.` | `17 × 24 = 408`; модель показала разложение `17 × (20 + 4)` |
| Код | HTTP API | `Напиши Swift-функцию isPalindrome(_ text: String) -> Bool: игнорируй регистр и пробелы. Добавь один пример.` | корректная функция с `lowercased()`, фильтрацией пробелов и сравнением с `reversed()`; пример возвращает `true` |

### CLI

```bash
ollama run qwen3:8b 'Какая столица Франции? Ответь одним словом.'
```

Ответ: `Париж`. Команда завершилась успешно.

### HTTP API

```bash
curl --header 'Content-Type: application/json' \
  --data '{
    "model":"qwen3:8b",
    "messages":[{"role":"user","content":"Вычисли 17 × 24 и кратко покажи ход вычисления."}],
    "stream":false
  }' \
  http://127.0.0.1:11434/v1/chat/completions
```

Запрос вернул HTTP `200`, поле `choices[0].message.content` содержит ответ
`408`. Аналогичный запрос с Swift-задачей также вернул HTTP `200`.

## Итог

Полноценная генеративная LLM запущена локально. Она отвечает через CLI и
OpenAI-совместимый HTTP API. В приложении Day 26 использует этот же endpoint
для обычного чата без OpenAI API key.
