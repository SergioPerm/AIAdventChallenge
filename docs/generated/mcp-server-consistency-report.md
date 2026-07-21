# Отчёт: согласованность списка MCP-серверов

## Проверенные источники

- `AIAdvent/App/MCPToolService.swift`
- `MCPServer/README.md`

## Что найдено

### 1. Приложение
В `AIAdvent/App/MCPToolService.swift` есть модель и роутер для multi-server MCP:

- `MCPServerConfiguration { id, title, endpoint }`
- `MultiMCPToolService`
- qualified tool name format: `serverID__nativeToolName`

Но в этом файле **нет встроенного списка конкретных серверов** и **нет списка endpoint'ов**. Файл задаёт только инфраструктуру роутинга и валидацию `serverID`.

### 2. Документация
В `MCPServer/README.md` документация перечисляет **7 серверов**:

- Research MCP — `:8000`
- Documents MCP — `:8001`
- Workspace MCP — `:8002`
- Indexing MCP — `:8003`
- Project MCP — `:8004`
- Support CRM MCP — `:8005`
- Project File MCP — `:8006`

Также README перечисляет native tools для каждого сервера.

### 3. Package config
Файл package config **не был подтверждён чтением** в рамках доступных шагов, поэтому по доказательствам из файлов нельзя верифицировать, совпадает ли он с README и приложением.

## Вывод

- Между `AIAdvent/App/MCPToolService.swift` и `MCPServer/README.md` **нет прямого противоречия**, потому что Swift-файл не фиксирует конкретный каталог серверов.
- Полную проверку согласованности между **приложением, package config и документацией** по имеющимся подтверждённым данным **завершить нельзя**, так как package config не прочитан.
- Дополнительно видно, что README местами устарел текстуально:
  - в начале сказано `Seven independent FastMCP servers`;
  - ниже разделы `Run all servers`, `Full usage example`, `real-HTTP flow` всё ещё используют формулировки про `four` servers.
  Это не ломает список серверов, но создаёт несогласованность в документации.

## Риски

- Если реальный список серверов задаётся в другом Swift-файле или config-файле, README может расходиться с фактической runtime-конфигурацией.
- README уже содержит внутренние текстовые артефакты старой конфигурации (`four servers`), значит риск устаревания документации высокий.

## Рекомендация

Нужна отдельная проверка файла package config и файла, где приложение реально создаёт массив `MCPServerConfiguration`, после чего можно сделать окончательный verdict по 3 источникам.
