# План реализации memory layers

## Цель

Сделать агента с явной моделью памяти из трех независимых слоев:

| Слой | Что хранит | Scope | Время жизни | Как попадает в prompt |
| --- | --- | --- | --- | --- |
| Краткосрочная память | Текущий диалог, последние сообщения, summary старого контекста | текущая ветка/диалог | очищается при сбросе диалога | последние N сообщений + optional summary |
| Рабочая память | Данные текущей задачи: цель, ограничения, решения в рамках задачи, чеклист, текущая стадия | текущая ветка/задача | очищается при новой задаче/сбросе рабочей памяти | отдельный system-блок перед сообщениями |
| Долговременная память | Профиль, устойчивые предпочтения, важные решения, знания о пользователе/проекте | глобально для агента | переживает очистку диалога | отдельный system-блок перед рабочей памятью |

Главный принцип: слои физически хранятся отдельно, а сохранение в каждый слой происходит через явный route/action.

## Что есть сейчас

- `Agent` хранит `messages`, `stickyFacts`, `branches`, `usageSummary`.
- `ChatHistoryRepository` уже сохраняет:
  - `chat_messages` как историю диалога;
  - `chat_facts` как текущий аналог долговременной памяти;
  - `chat_branches`;
  - `chat_usage_metrics`.
- `PersistentStore` уже содержит миграцию `chat_summaries`, но код чтения/записи summary сейчас не используется.
- UI уже показывает токены/стоимость/context usage. Этот блок нужно сохранить.
- После предыдущей задачи есть iOS и macOS target, значит новый memory UI надо либо сделать общим SwiftUI, либо добавить платформенные варианты.

## Архитектура

### 1. Модели памяти

Добавить новые модели:

```swift
enum MemoryLayer: String, Codable, CaseIterable {
	case shortTerm
	case working
	case longTerm
}

enum MemoryEntryKind: String, Codable, CaseIterable {
	case profile
	case preference
	case constraint
	case task
	case decision
	case note
	case knowledge
	case summary
}

struct MemoryEntry: Codable, Identifiable, Equatable {
	let id: String
	let layer: MemoryLayer
	let kind: MemoryEntryKind
	let key: String
	let value: String
	let branchID: String?
	let createdAt: Date
	let updatedAt: Date
}
```

Разделение по scope:

- `shortTerm`: остается в `chat_messages` + `chat_summaries`; отдельные manual notes можно хранить как `MemoryEntry(layer: .shortTerm)`.
- `working`: `MemoryEntry(layer: .working, branchID: activeBranchID)`.
- `longTerm`: `MemoryEntry(layer: .longTerm, branchID: nil)`.

### 2. Хранилище

В `PersistentStore` добавить миграции:

```sql
CREATE TABLE memory_entries (
	id TEXT PRIMARY KEY,
	layer TEXT NOT NULL,
	kind TEXT NOT NULL,
	key TEXT NOT NULL,
	value TEXT NOT NULL,
	branchID TEXT,
	createdAt DOUBLE NOT NULL,
	updatedAt DOUBLE NOT NULL
);

CREATE UNIQUE INDEX memory_entries_unique_scope_key
ON memory_entries(layer, IFNULL(branchID, ''), key);

CREATE TABLE memory_events (
	id TEXT PRIMARY KEY,
	action TEXT NOT NULL,
	layer TEXT NOT NULL,
	kind TEXT,
	key TEXT,
	value TEXT,
	branchID TEXT,
	createdAt DOUBLE NOT NULL
);
```

`memory_events` нужен для проверки: видно, что именно и куда было сохранено.

Старую таблицу `chat_facts` не удалять сразу. План миграции:

1. При первом запуске прочитать `chat_facts`.
2. Скопировать их в `memory_entries` как `layer = longTerm`, `kind = knowledge`.
3. В дальнейшем UI и prompt builder используют только новую модель.

### 3. MemoryRepository

Добавить отдельный репозиторий:

```swift
final class MemoryRepository {
	func fetchEntries(layer: MemoryLayer, branchID: String?) throws -> [MemoryEntry]
	func upsertEntry(_ entry: MemoryEntry) throws
	func deleteEntry(id: String) throws
	func reset(layer: MemoryLayer, branchID: String?) throws
	func saveEvent(_ event: MemoryEvent) throws
}
```

`ChatHistoryRepository` оставить для сообщений, веток и usage metrics.

### 4. MemoryService

Добавить сервис, который отвечает за явный выбор слоя:

```swift
final class MemoryService {
	func saveManualEntry(layer: MemoryLayer, kind: MemoryEntryKind, key: String, value: String)
	func routeUserMessageForMemory(...)
	func updateWorkingMemoryFromConversation(...)
	func buildMemoryContext(...)
}
```

Правила сохранения:

- Краткосрочная память:
  - автоматически: последние N сообщений текущей ветки;
  - автоматически: summary старых сообщений, когда окно становится большим;
  - вручную: "Save to short-term note".
- Рабочая память:
  - вручную: пользователь добавляет/редактирует key-value в UI;
  - опционально: LLM-router предлагает entries после ответа, но сохраняет только при включенном `autoUpdateWorkingMemory`.
- Долговременная память:
  - вручную: пользователь добавляет/редактирует profile/preference/constraint/decision/knowledge;
  - из сообщения: context menu "Save to long-term";
  - опционально: LLM-router предлагает stable facts, но сохраняет только при включенном `autoUpdateLongTermMemory`.

Важно: auto-router должен возвращать структурированный JSON с `layer`, `kind`, `key`, `value`. Неизвестные layer/kind отклоняются и пишутся в debug/error state.

## Prompt assembly

Вынести сборку prompt из `Agent.makeRequestMessages` в отдельный `PromptBuilder`.

Порядок:

```text
1. Base system prompt
2. Long-term memory block
3. Working memory block
4. Short-term summary block
5. Last N chat messages
6. Current user message
```

Пример system-блоков:

```text
[Long-term memory]
- language: русский
- style: кратко и технически
- project: AIAdvent iOS/macOS app

[Working memory]
- task: реализовать memory layers
- constraint: хранить слои отдельно
- decision: сохранить token metrics UI

[Short-term summary]
Пользователь попросил сначала подготовить markdown-план.
```

Добавить toggles включения слоев в prompt:

- `includeShortTermMemory`
- `includeWorkingMemory`
- `includeLongTermMemory`

Это нужно для проверки влияния на ответы ассистента.

Важно: system prompt и memory blocks отправляются при каждом запросе, потому что текущий `Chat Completions` запрос не является магической серверной сессией. Чтобы не раздувать стоимость, отправляем не всю историю, а компактную сборку:

- короткий base system prompt;
- только выбранные memory layers;
- summary старого short-term контекста;
- последние N сообщений.

Static/repeated content держим в начале prompt, чтобы использовать prompt caching там, где оно сработает.

## Изменения в Agent

Текущий `ContextStrategy` для Day 11 не используем:

- убрать `Strategy` picker из iOS/macOS UI;
- убрать `ContextStrategy` из формирования prompt;
- оставить ветки как отдельную фичу, но не как стратегию памяти;
- рабочую память хранить отдельно для каждой ветки через `branchID`;
- управление prompt делать через toggles слоев: short-term, working, long-term.

Так модель памяти остается явной: не пользователь выбирает старую стратегию `slidingWindow/stickyFacts/branching`, а приложение показывает, какие слои памяти включены и что именно попало в prompt.

Новые published-состояния:

```swift
@Published private(set) var shortTermSummary: String?
@Published private(set) var workingMemory: [MemoryEntry]
@Published private(set) var longTermMemory: [MemoryEntry]
@Published private(set) var memoryEvents: [MemoryEvent]
@Published private(set) var memoryLayerSettings: MemoryLayerSettings
@Published private(set) var lastPromptPreview: String?
```

Метрики токенов не ломать: `ChatUsageSummary` остается, UI с Request/Response/Cost/Context остается.

## UI

Можно полностью перестроить настройки, кроме блока подсчета токенов.

### Общий UI

Добавить экран/панель `MemoryLayersView`:

- `Short-term`
  - последние N сообщений;
  - summary;
  - кнопка reset short-term/current dialog;
  - список manual short notes.
- `Working`
  - key-value entries текущей ветки;
  - add/edit/delete;
  - reset working memory;
  - toggle auto-update.
- `Long-term`
  - global profile/decisions/knowledge;
  - add/edit/delete;
  - reset long-term;
  - toggle auto-update.
- `Events`
  - последние операции: `add`, `set`, `delete`, `reset`, `routerRejected`.
- `Prompt Preview`
  - что реально уйдет в API с активными слоями.

### iOS

- В header заменить `Strategy` на компактный блок `Memory`.
- Добавить кнопку `Memory` рядом с model picker.
- Открывать `MemoryLayersView` как sheet.
- У сообщений добавить context menu:
  - "Save to working memory";
  - "Save to long-term memory";
  - "Save to short-term note".

### macOS

- В sidebar добавить секции `Memory Layers`, `Layer Toggles`, `Prompt Preview`.
- Toolbar:
  - `Memory`;
  - `Prompt`;
  - `Clear Dialog`;
  - `Reset Working`.
- У сообщений добавить context menu с теми же save actions.

## Проверка

### Сценарий 1: раздельное сохранение

1. Добавить long-term:
   - `language = русский`
   - `style = кратко и технически`
2. Добавить working:
   - `task = реализовать memory layers`
   - `constraint = не ломать token metrics`
3. Написать сообщение:
   - "Сформулируй следующий шаг реализации"
4. Проверить:
   - long-term entries лежат только в long-term;
   - working entries лежат только в working;
   - текущие сообщения лежат в short-term;
   - `memory_events` показывает операции.

### Сценарий 2: влияние слоев

1. Все слои включены:
   - ответ должен быть на русском, краткий, учитывать текущую задачу и constraint.
2. Выключить long-term:
   - ответ теряет стиль/язык из профиля.
3. Выключить working:
   - ответ перестает учитывать текущую задачу/constraint.
4. Выключить short-term:
   - ответ теряет недавний контекст диалога.
5. Открыть `Prompt Preview` и подтвердить, какие блоки реально ушли в API.

### Сценарий 3: сбросы

1. `Clear Dialog` очищает short-term сообщения, но не трогает working/long-term.
2. `Reset Working` очищает только рабочую память текущей ветки.
3. `Reset Long-term` очищает только глобальную память.
4. `Reset All Memory` очищает все три слоя после подтверждения.

## Этапы реализации

1. Добавить модели `MemoryLayer`, `MemoryEntryKind`, `MemoryEntry`, `MemoryEvent`, `MemoryLayerSettings`.
2. Добавить миграции БД для `memory_entries` и `memory_events`.
3. Реализовать `MemoryRepository`.
4. Реализовать `PromptBuilder`.
5. Убрать `ContextStrategy` из `Agent.send` и переписать `makeRequestMessages` на prompt assembly через memory layers.
6. Подключить published-состояния памяти во `ViewModel`.
7. Добавить ручные методы:
   - save entry;
   - delete entry;
   - reset layer;
   - toggle layer in prompt;
   - prompt preview.
8. Добавить `MemoryLayersView` для iOS/macOS.
9. Обновить iOS header/settings: убрать Strategy, добавить Memory, не удалять token metrics.
10. Обновить macOS sidebar/settings: убрать Strategy, добавить Memory Layers, не удалять token metrics.
11. Добавить context menu для сохранения сообщения в выбранный слой.
12. Добавить auto-router как опциональный режим.
13. Добавить/обновить README или demo notes с результатом проверки.
14. Прогнать сборки:
    - `AIAdvent` iOS Simulator;
    - `AIAdventMac` macOS.

## Риски и решения

- Риск: долговременная память загрязнится временными деталями.
  - Решение: long-term auto-router выключен по умолчанию или требует подтверждения.
- Риск: prompt станет слишком большим.
  - Решение: лимиты на entries per layer, summary для short-term, token breakdown по слоям.
- Риск: текущие `stickyFacts` конфликтуют с новой long-term памятью.
  - Решение: одноразовая миграция в `memory_entries`, UI больше не пишет в `chat_facts`.
- Риск: branching смешает рабочую память разных задач.
  - Решение: working memory всегда scoped by `branchID`.
- Риск: UI станет тяжелым.
  - Решение: оставить токены в текущем месте, а memory details открыть в sheet/sidebar.

## Источники для ориентира

- Swift-пример: https://github.com/VladislavEllert/AIAdventChallange/tree/main/week-03/day-11
- Kotlin-пример: https://github.com/kirilltkachev-92/AI-Advent-Challenge-8/tree/main/day%2011
- Python-пример: https://github.com/GavrisAS/AI_Advent_Challenge_public/tree/main/weeks/week-03/day-11-memory-layers
