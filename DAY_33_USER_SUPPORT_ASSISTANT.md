# AI Advent — День 33: ассистент поддержки пользователей

## Что добавлено

В macOS-приложении появился режим **Day 33 — User Support Assistant**. Он отвечает
на вопросы о самом AIAdvent с учётом конкретного обращения пользователя:

```text
/support SUP-1003 Почему не проходит авторизация OpenAI?
```

Каждый запрос проходит фиксированный grounded pipeline:

```text
ticket ID + question
  → Support CRM MCP (:8005, read-only JSON)
  → Indexing MCP (:8003, только support knowledge base)
  → OpenAI generation
  → проверка точных RAG-цитат
```

Контекст тикета и общие инструкции разделены. CRM сообщает только подтверждённые
операционные факты, например HTTP-статус или то, что поле ключа пусто. Инструкции
для пользователя берутся только из Markdown-базы знаний и сопровождаются
проверяемыми цитатами `[S1]`.

## Данные

Синтетические CRM-данные и база знаний находятся в:

```text
MCPServer/data/support/
├── users.json
├── tickets.json
└── knowledge_base/
```

`SUP-1003` и `SUP-1004` отвечают на один вопрос об авторизации, но содержат
разные подтверждённые обстоятельства: в первом случае ключ не введён после
перезапуска, во втором — ключ передан, но провайдер вернул `401`.

## Запуск

В двух терминалах из `MCPServer`:

```bash
.venv/bin/uv run aiadvent-indexing-mcp
.venv/bin/uv run aiadvent-support-mcp
```

Перед первым support-запросом откройте **Document Index** в macOS-приложении и
постройте индекс для корня `AIAdventProject`. Ассистент ограничивает retrieval
путём `MCPServer/data/support/knowledge_base/`, поэтому не использует код
проекта как FAQ.

Затем выберите режим **Day 33 — User Support Assistant**, введите OpenAI API key
в защищённое поле и отправьте одну из команд:

```text
/support SUP-1003 Почему не проходит авторизация OpenAI?
/support SUP-1004 Почему не проходит авторизация OpenAI?
/support SUP-1001 Почему локальный RAG не отвечает?
```

## Проверки

```bash
cd MCPServer
.venv/bin/uv run pytest tests/test_support_mcp_server.py tests/test_indexing_retrieval.py tests/test_servers.py -q
```

Тесты не делают сетевых запросов и не требуют API key или Ollama.

Сценарий записи: [`DAY_33_USER_SUPPORT_ASSISTANT_SCREENCAST.md`](DAY_33_USER_SUPPORT_ASSISTANT_SCREENCAST.md).
