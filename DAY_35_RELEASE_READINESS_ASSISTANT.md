# AI Advent — День 35: Release Readiness Assistant

## Реальная задача

Перед демо или публикацией AIAdvent нужно вручную собрать состояние Git,
версию приложения, результаты проверок и список рисков, а затем написать
release notes и checklist. **Day 35 — Release Readiness Assistant** делает
этот preflight для текущего локального репозитория.

Это не попытка автоматически выпустить приложение в App Store. Загрузка в
App Store Connect, code signing и Xcode archive требуют Apple credentials и
полного Xcode, поэтому всегда остаются отдельными ручными шагами.

## Как работает AI

```text
цель подготовки релиза
  → collect_release_context
  → run_release_checks
  → AI создаёт evidence-based release notes, риски и checklist
  → write_release_report
  → docs/generated/release-readiness-<version>.md + unified diff
```

Release Prep MCP выполняет детерминированные операции:

- читает Git branch, HEAD, working tree, diff, последние коммиты;
- получает версию и build из `AIAdvent/Info.plist`;
- добавляет выдержки из `README.md` и материалов Day 32–34;
- запускает фиксированный набор проверок: `git diff --check`, MCP Python tests
  и `swiftc -parse` для ключевых Swift-файлов.

AI не получает shell-доступ. На основании этих фактов он создаёт Markdown с
release notes, результатами проверок, рисками, ручным checklist и секцией
«Не проверено автоматически». При ошибке проверки AI обязан отметить риск, а
не скрывать его.

## Безопасные границы

Release Prep MCP слушает `http://127.0.0.1:8007/mcp` и предоставляет только:

- `collect_release_context`;
- `run_release_checks`;
- `write_release_report`.

Сервер не принимает команды от модели, не делает push/tag, не меняет Git-state,
не читает credentials, не подписывает сборку и не загружает приложение. Запись
разрешена только в `docs/generated/release-readiness-<version>.md`.

## Запуск и демонстрация

```bash
cd MCPServer
.venv/bin/uv run aiadvent-release-prep-mcp
```

В AIAdvent Desktop включите **Use MCP orchestration**, выберите
**Day 35 — Release Readiness** и отправьте:

```text
Подготовь release package для текущей версии и укажи, что блокирует публикацию.
```

В **Last MCP Flow** последовательно появятся `collect_release_context`,
`run_release_checks` и `write_release_report`. Итоговый ответ сообщает версию,
статус готовности, риски, путь сохранённого отчёта и diff.

## Проверка реализации

```bash
cd MCPServer
.venv/bin/uv run pytest tests/test_release_prep_mcp_server.py tests/test_servers.py -q
```

Сценарий записи: [`DAY_35_RELEASE_READINESS_SCREENCAST.md`](DAY_35_RELEASE_READINESS_SCREENCAST.md).
