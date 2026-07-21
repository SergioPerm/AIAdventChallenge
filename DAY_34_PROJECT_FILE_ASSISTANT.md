# AI Advent — День 34: ассистент для работы с файлами проекта

## Что добавлено

В macOS-приложении появился режим **Day 34 — Project File Assistant**. В этом
режиме пользователь описывает цель проекта, а модель сама инициирует безопасную
цепочку файловых операций через Project File MCP:

```text
цель
  → list_project_files или search_project_text
  → read_project_file (минимум два файла)
  → анализ
  → write_generated_markdown
  → сохранённый Markdown + unified diff
```

Project File MCP работает на `http://127.0.0.1:8006/mcp`. Он читает только
текстовые файлы под корнем проекта и не открывает `.env`, `.git`, `.venv`,
`node_modules`, build/output-папки или ключи. Единственная операция записи
создаёт или обновляет Markdown строго в `docs/generated/`.

## Демонстрационные цели

```text
Найди все места подключения MCP-серверов и подготовь карту интеграций.

Проверь, согласован ли список MCP-серверов между приложением, package config и документацией; подготовь отчёт.
```

В первом сценарии ассистент должен сам обнаружить и сопоставить, как минимум,
`AIAdvent/Mac/AIAdventMacApp.swift`, `AIAdvent/App/MCPToolService.swift` и
`MCPServer/README.md`, после чего сохранить отчёт в `docs/generated/`.
Во втором он сопоставляет приложение, `MCPServer/pyproject.toml` и документацию
и создаёт audit report с diff.

## Запуск

```bash
cd MCPServer
.venv/bin/uv run aiadvent-project-files-mcp
```

Затем в AIAdvent Desktop выберите **Day 34 — Project File Assistant**, введите
OpenAI API key и отправьте одну из целей. В sidebar появится **Last MCP Flow**;
ответ содержит список прочитанных файлов, результат анализа, сохранённый путь и
diff, возвращённый MCP.

Сценарий записи: [`DAY_34_PROJECT_FILE_ASSISTANT_SCREENCAST.md`](DAY_34_PROJECT_FILE_ASSISTANT_SCREENCAST.md).

## Проверки

```bash
cd MCPServer
.venv/bin/uv run pytest tests/test_project_files_mcp_server.py tests/test_servers.py -q
```

Проверки покрывают поиск по нескольким файлам, запрет выхода из песочницы,
блокировку секретов и запись с детерминированным unified diff.
