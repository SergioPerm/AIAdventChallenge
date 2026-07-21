# Release Readiness Report — AIAdvent 1.0

## Версия и исходное состояние

- **Release version:** `1.0`
- **Build:** `1`
- **Branch:** `task/day35`
- **HEAD commit:** `b418f87` — `Day 34 done`
- **Repository root:** `/Users/sergiolechini/Documents/iOS/Projects/AIAdventProject`
- **Working tree:** есть незакоммиченные и новые файлы.

## Краткие release notes

- Добавлен режим macOS-чата **Day 35 — Release Readiness**.
- Подключён новый MCP-сервер **Release Prep MCP** на `:8007`.
- Release assistant собирает факты о Git/app version, запускает фиксированные preflight-проверки и сохраняет Markdown-отчёт в `docs/generated/`.
- Обновлены README/MCP-документация и тесты регистрации MCP tool sets.
- Изменения Swift затрагивают выбор режима, routing MCP tools и UI-подсказки для release readiness сценария.

## Изменения в рабочем дереве

Изменённые tracked-файлы:

- `AIAdvent/App/AIAdventModel.swift`
- `AIAdvent/App/AIAdventRequestViewModel.swift`
- `AIAdvent/App/Agent.swift`
- `AIAdvent/Mac/AIAdventDesktopView.swift`
- `AIAdvent/Mac/AIAdventMacApp.swift`
- `MCPServer/README.md`
- `MCPServer/pyproject.toml`
- `MCPServer/tests/test_servers.py`
- `README.md`

Новые untracked-файлы:

- `DAY_35_RELEASE_READINESS_ASSISTANT.md`
- `DAY_35_RELEASE_READINESS_SCREENCAST.md`
- `MCPServer/src/release_prep_mcp_server/`
- `MCPServer/tests/test_release_prep_mcp_server.py`
- `docs/generated/release-readiness-1.0.md`

Diff stat:

```text
AIAdvent/App/AIAdventModel.swift            |  3 ++
AIAdvent/App/AIAdventRequestViewModel.swift |  6 ++-
AIAdvent/App/Agent.swift                    | 73 ++++++++++++++++++++++++-----
AIAdvent/Mac/AIAdventDesktopView.swift      | 14 ++++++
AIAdvent/Mac/AIAdventMacApp.swift           |  5 ++
MCPServer/README.md                         | 10 +++-
MCPServer/pyproject.toml                    |  2 +
MCPServer/tests/test_servers.py             |  8 ++++
README.md                                   | 10 ++++
9 files changed, 118 insertions(+), 13 deletions(-)
```

## Автоматические проверки

| Check | Status | Details | Duration |
|---|---:|---|---:|
| `git_diff_check` | passed | `git diff --check` завершился без вывода | 29 ms |
| `mcp_python_tests` | passed | `52 passed in 0.77s` | 1043 ms |
| `swift_syntax` | passed | Swift parse для изменённых Swift-файлов завершился без вывода | 273 ms |

## Release readiness

- **Статус локального preflight:** готово к ручному релизу.
- **Автоматические проверки:** все пройдены.
- **Публикация:** требует ручных шагов и отдельной проверки credentials/tooling.

## Риски и блокеры публикации

### Материальные риски

- В working tree есть незакоммиченные tracked-изменения и untracked-файлы. Перед публикацией нужно явно решить, что входит в release package.
- HEAD `b418f87` указывает на `Day 34 done`, а Day 35 изменения находятся в рабочем дереве; опубликованный артефакт должен соответствовать выбранному commit/source snapshot.
- Автоматически проверен только Swift syntax parse, не полноценная Xcode-сборка/архив.

### Блокирует фактическую публикацию

- Нет автоматической проверки **App Store Connect upload**.
- Нет автоматической проверки **code signing**.
- Нет автоматической проверки **Xcode archive**.
- Требуется ручная финализация release snapshot: commit/tag/archive/upload не выполнялись этим ассистентом.

## Manual publication checklist

- [ ] Проверить, какие незакоммиченные и untracked-файлы входят в релиз.
- [ ] Зафиксировать release snapshot обычным процессом команды.
- [ ] Открыть проект в Xcode и выполнить clean build.
- [ ] Создать Xcode archive для нужной platform/configuration.
- [ ] Проверить signing team, provisioning profiles и entitlements.
- [ ] Прогнать ручной smoke test macOS-приложения, включая режим **Day 35 — Release Readiness**.
- [ ] Проверить запуск Release Prep MCP на `http://127.0.0.1:8007/mcp` в demo/release окружении.
- [ ] Загрузить архив в App Store Connect или другой канал публикации.
- [ ] Проверить metadata/release notes в канале публикации.
- [ ] После загрузки проверить processing/status в App Store Connect.

## Не проверено автоматически

App Store Connect upload, code signing и Xcode archive требуют отдельные credentials/tools и должны быть проверены вручную вне этого release-readiness preflight.

## Итог

Локальный release package для версии `1.0` проходит доступные автоматические проверки и может переходить к ручному release flow. Фактическую публикацию блокируют непроверенные вручную App Store Connect upload, code signing, Xcode archive, а также необходимость финализировать source snapshot из текущего dirty working tree.
