# День 32 — AI-ревью PR

Ревью запускается из нашего macOS-приложения, а не из отдельного внешнего
скрипта. Это ручной pipeline: по условию задания реактивный trigger GitHub
не обязателен.

## Что происходит после `/review`

```text
локально checkout-нутая ветка PR
        ↓
Project MCP: branch + changed files + unified diff против main
        ↓
Indexing MCP / RAG: README + docs + исходный код
        ↓
OpenAI model
        ↓
Potential bugs / Architecture problems / Recommendations
```

Project MCP выполняет только фиксированные read-only команды Git. Код из
изменённой ветки не запускается: в модель передаётся только diff как данные.

## Подготовка

1. Запустите Ollama: она используется локальным RAG для embeddings.
2. Запустите Indexing MCP на `:8003` и Project MCP на `:8004`.
3. В Indexing MCP проиндексируйте `README.md`, `docs/` и исходники проекта.
4. Заберите ветку тестового PR локально и checkout-ните её. Нужна доступная
   базовая ветка `main` или `origin/main`.

```bash
git fetch origin
git switch <ветка-PR>
```

## Запуск

1. Откройте macOS-приложение.
2. В `Mode` выберите **Day 32 — AI PR Review**.
3. Выберите OpenAI model и вставьте API key в защищённое поле. Ключ не
   сохраняется в репозитории.
4. Введите `/review` и отправьте сообщение.

Можно сузить задачу: `/review проверь обработку ошибок и изменения Agent.swift`.

В результате в чате появится текст ревью с разделами **Potential bugs**,
**Architecture problems** и **Recommendations**, а в MCP trace будет виден
вызов `project__get_pull_request_review_context`. RAG-источники и цитаты
остаются в сообщении, поэтому видно, какой контекст проекта использовал
ассистент.

## Ограничения

- Сравниваются закоммиченные изменения текущей ветки с merge-base `main`.
- Большой diff обрезается Project MCP до 18 000 символов, и приложение явно
  показывает этот факт в контексте модели.
- Это помощник по ревью, а не замена проверки человеком.
