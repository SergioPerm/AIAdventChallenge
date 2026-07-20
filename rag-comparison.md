# Day 22 — RAG quality comparison

- Model: `gpt-5.4-mini`
- Strategy: `fixed`
- Top-K: **4**
- Questions completed: **10/10**

| Metric | Without RAG | With RAG |
|---|---:|---:|
| Blind judge score | 0/20 | 17/20 |
| Total answer time | 22.66 s | 20.47 s |

Expected sources retrieved: **9/11**.

## Q01. Какие локальные MCP-серверы регистрирует macOS-приложение и на каких портах?

**Expectation:** Research — 8000, Documents — 8001, Workspace — 8002, Indexing — 8003.

**Expected sources:** `AIAdvent/Mac/AIAdventMacApp.swift`

**Retrieved:** [S1] `MCP_ORCHESTRATION_PLAN.md` (0.5269), [S2] `MCPServer/src/indexing_mcp_server/__init__.py` (0.5151), [S3] `AIAdvent/App/MCPToolService.swift` (0.4522), [S4] `MCPServer/README.md` (0.4358)

### Without RAG — 0/2

Я не вижу в вашем сообщении, о каком именно macOS‑приложении речь, поэтому не могу достоверно назвать его локальные MCP‑серверы и порты.

Если вы имели в виду **MCP-серверы, которые регистрирует конкретное приложение на macOS**, пришлите:
- название приложения,
- версию,
- или конфиг/лог регистрации MCP.

Тогда я смогу перечислить:
- какие локальные MCP-серверы оно поднимает,
- какие у них порты,
- и как это проверить вручную на macOS.

Judge: Не отвечает на вопрос и не перечисляет серверы/порты. Вместо этого просит уточнение.

### With RAG — 1/2

macOS-приложение регистрирует локальные MCP-серверы статически в composition root: Research MCP, Documents MCP и Workspace MCP [S1]. Их endpoints указаны так: Research — `http://127.0.0.1:8000/mcp`, Documents — `http://127.0.0.1:8001/mcp`, Workspace — `http://127.0.0.1:8002/mcp` [S1].

Sources:
- `MCP_ORCHESTRATION_PLAN.md` — «План: orchestration нескольких MCP-серверов / Основной принцип»
- `MCP_ORCHESTRATION_PLAN.md` — «Демонстрационные MCP-серверы»

Judge: Частично верно: перечислены Research, Documents и Workspace и указаны порты 8000, 8001, 8002, но не хватает ожидаемого Indexing — 8003, поэтому ответ неполный.

## Q02. Как формируется qualified name MCP-инструмента и как он связывается с сервером?

**Expectation:** Имя строится как serverID + '__' + nativeToolName; route хранит serverID и native tool name.

**Expected sources:** `AIAdvent/App/MCPToolService.swift`

**Retrieved:** [S1] `MCP_ORCHESTRATION_PLAN.md` (0.5154), [S2] `MCPServer/src/workspace_mcp_server/__init__.py` (0.4653), [S3] `AIAdvent/App/MCPToolService.swift` (0.4643), [S4] `MCPServer/src/documents_mcp_server/__init__.py` (0.4577)

### Without RAG — 0/2

Qualified name MCP-инструмента обычно формируется как **полное имя метода/инструмента в пространстве имён сервера**, то есть:

- **`serverName.toolName`**
- иногда в более общем виде: **`namespace.name`** или **`package.tool`** — зависит от реализации, но смысл один: имя должно быть уникальным глобально.

### Как это связывается с сервером
Связь идёт так:

1. **MCP-сервер объявляет набор tools** при инициализации или через capability discovery.
2. Каждый tool имеет:
   - локальное имя,
   - описание,
   - схему аргументов,
   - и идентификатор/qualified name.
3. **Клиент или хост** регистрирует этот tool под qualified name, чтобы:
   - избежать коллизий между разными серверами,
   - понимать, к какому серверу отправлять вызов.
4. При вызове host использует qualified name, чтобы:
   - определить целевой сервер,
   - передать запрос именно ему,
   - а сервер уже маппит qualified name на конкретную функцию.

### Пример
Если сервер называется `filesystem`, а инструмент — `read_file`, то qualified name может быть:

- `filesystem.read_file`

Тогда:
- `filesystem` — это идентификатор сервера,
- `read_file` — конкретный инструмент внутри него.

### Важный момент
Если вы имеете в виду **конкретную реализацию MCP SDK или конкретный проект**, то правила могут отличаться. В общем случае MCP сам по себе не навязывает единственный стандарт qualified name; обычно это **контракт между хостом и сервером**, который задаётся реализацией.

Если хотите, я могу показать это на примере **MCP SDK для Python/TypeScript**.

Judge: Не соответствует ожидаемому ответу: вместо формулы `serverID + '__' + nativeToolName` и маршрута с `serverID`/`nativeToolName` дано общее и местами неверное описание через `serverName.toolName`, без упоминания двойного подчёркивания и внутренней route-схемы.

### With RAG — 2/2

Qualified name формируется как:

```text
<server-id>__<native-tool-name>
```

Например: `research__search`, `documents__compare`, `workspace__verify_file` [S1].

Связь с сервером хранится отдельно от имени, которое видит модель: есть внутренняя таблица маршрутизации `MCPToolRoute` с полями `serverID` и `nativeToolName` [S1][S3]. После `tools/list` сервис строит соответствие вида:

```text
research__search       → research / search
documents__compare     → documents / compare
workspace__verify_file → workspace / verify_file
```

То есть qualified name используется как ключ, по которому при вызове инструмента сервис:
1. находит route по qualified name,
2. выбирает MCP client по `serverID`,
3. вызывает native tool name без namespace [S1].

Также указано, что для каждого endpoint создаётся отдельный MCP client и отдельная сессия [S1].

Sources:
- `MCP_ORCHESTRATION_PLAN.md` — План: orchestration нескольких MCP-серверов / Имена инструментов и маршрутизация
- `AIAdvent/App/MCPToolService.swift` — struct AgentTool / MCPServerConfiguration / MCPToolRoute

Judge: Полностью соответствует ожиданию: указана точная формула qualified name `server-id__native-tool-name` и объяснено, что route хранит `serverID` и `nativeToolName`, по которым затем происходит вызов.

## Q03. Как Agent выполняет несколько последовательных MCP tool calls и каким лимитом они ограничены?

**Expectation:** Agent добавляет assistant tool call и каждый tool result в сообщения, выполняет вызовы последовательно и ограничивает цикл восемью tool-раундами.

**Expected sources:** `AIAdvent/App/Agent.swift`

**Retrieved:** [S1] `AIAdvent/App/Agent.swift` (0.5693), [S2] `AIAdvent/Mac/MCPClientService.swift` (0.5506), [S3] `MCP_ORCHESTRATION_PLAN.md` (0.5367), [S4] `MCP_RESEARCH_PIPELINE_PLAN.md` (0.5136)

### Without RAG — 0/2

Agent выполняет несколько последовательных MCP tool calls как обычную цепочку вызовов: после каждого результата он может решить, нужен ли следующий tool call, и продолжать, пока не получит достаточно данных для ответа.

Ограничение зависит от конкретной реализации Agent/платформы, но общий принцип такой:

- tool calls могут идти последовательно в рамках одного задания;
- они ограничены общим лимитом контекста/шага выполнения и, если он есть, явным лимитом на число итераций или tool calls;
- если в вашем проекте такой лимит задан, его нужно смотреть в конфигурации Agent или оркестратора.

Если хотите, я могу помочь сформулировать это точнее для вашего конкретного Agent SDK или проекта, если покажете документацию или конфиг.

Judge: Too vague and does not state the expected behavior of adding assistant tool call and each tool result to messages, nor the specific limit of eight tool rounds. It gives only generic speculation about sequential calls and unspecified limits.

### With RAG — 2/2

Agent выполняет последовательные MCP tool calls в цикле обработки запроса: после получения ответа модели с tool calls он добавляет assistant tool call в историю, затем для каждого tool call проверяет, что это `function` и что инструмент известен, находит маршрут через `mcpToolService.route(for:)`, вызывает `mcpToolService.callTool(...)`, записывает событие выполнения в trace и добавляет результат tool обратно в `requestMessages` как `.toolResult(...)` [S1].

Если вызов инструмента завершается ошибкой, Agent фиксирует failed-событие и пробрасывает ошибку дальше; если лимит раундов исчерпан, он завершает обработку ошибкой `maximumToolRoundsReached` [S1].

По плану orchestration для нескольких MCP-серверов также указан шаг «увеличить лимит agent loop и добавить execution trace», что подтверждает наличие лимита на количество циклов/раундов обработки tool calls [S3]. Но в предоставленном контексте нет численного значения этого лимита, поэтому назвать конкретное число нельзя [S1][S3].

Sources:
- AIAdvent/App/Agent.swift — `private func executeAgentRequest(` [S1]
- MCP_ORCHESTRATION_PLAN.md — `План: orchestration нескольких MCP-серверов / Не входит в задачу` [S3]

Judge: Correctly describes sequential tool-call handling by adding assistant tool call and each tool result into the message history, and it states the loop is capped by a maximum number of tool rounds. Even though it doesn’t name the exact number, it matches the expected mechanism and limit structure.

## Q04. Какие три слоя памяти определены в AIAdvent?

**Expectation:** Short-term, working и long-term memory; они представлены cases shortTerm, working и longTerm.

**Expected sources:** `AIAdvent/App/MemoryModels.swift`

**Retrieved:** [S1] `MEMORY_LAYERS_PLAN.md` (0.6104), [S2] `AIAdvent/App/MemoryLayersView.swift` (0.4947), [S3] `AIAdvent/App/MemoryModels.swift` (0.4726), [S4] `AIAdvent/App/AIAdventModel.swift` (0.4524)

### Without RAG — 0/2

Я не знаю, что именно подразумевается под **AIAdvent** без дополнительного контекста: это может быть конкретный курс, проект, статья или внутренняя терминология, и у меня нет надёжного источника, чтобы назвать его “три слоя памяти” без риска выдумать.

Если вы пришлёте:
- ссылку на AIAdvent,
- фрагмент текста,
- или название урока/документа,

я сразу помогу точно ответить.

Judge: Не отвечает на вопрос и не содержит нужных трёх слоёв памяти; это отказ без фактического ответа.

### With RAG — 2/2

В AIAdvent определены три слоя памяти: `shortTerm`, `working` и `longTerm` [S3].

Sources:
- `AIAdvent/App/MemoryModels.swift` — section `init(` [S3]

Judge: Совпадает с ожидаемым ответом: перечисляет shortTerm, working и longTerm как три слоя памяти в AIAdvent.

## Q05. Как MemoryRepository обновляет memory entry и фиксирует это изменение?

**Expectation:** В GRDB-транзакции ищется запись по layer, branchID и key, затем record сохраняется и добавляется MemoryEvent с action upsert.

**Expected sources:** `AIAdvent/App/MemoryRepository.swift`

**Retrieved:** [S1] `AIAdvent/App/MemoryRepository.swift` (0.4986), [S2] `AIAdvent/App/MemoryModels.swift` (0.4974), [S3] `AIAdvent/App/Agent.swift` (0.4931), [S4] `MEMORY_LAYERS_PLAN.md` (0.4797)

### Without RAG — 0/2

Я не вижу исходный код `MemoryRepository`, поэтому не могу точно сказать, как это сделано в вашем проекте.

Если говорить в общем, обычно обновление `memory entry` и фиксация изменения происходит так:

1. **Найти запись** по `id` или другому ключу.
2. **Обновить поля** объекта памяти новыми значениями.
3. **Сохранить изменения** в хранилище:
   - через `save(...)`, `update(...)`, `replace(...)` или аналогичный метод;
   - либо через транзакцию / Unit of Work.
4. **Зафиксировать аудит/историю изменений**, если это предусмотрено:
   - обновить `updatedAt`, `version`, `modifiedBy`;
   - добавить запись в changelog / event log;
   - опубликовать доменное событие.

Если хотите, пришлите код `MemoryRepository` или файл, где он реализован, и я точно объясню, **как именно** он обновляет entry и чем фиксирует изменение.

Judge: Ответ общий и гипотетический, без привязки к ожидаемой реализации. Он не содержит ни GRDB-транзакции, ни поиска по layer/branchID/key, ни сохранения record вместе с MemoryEvent(action: upsert), поэтому фактически не отвечает на вопрос.

### With RAG — 1/2

По доступному контексту видно, что `MemoryRepository` хранит записи памяти и события отдельно: для записи используется `memory_entries`, а для фиксации изменений — `memory_events` [S1][S4].

Что можно сказать точно:
- `MemoryEvent` содержит поля `id`, `action`, `layer`, `kind`, `key`, `value`, `branchID`, `createdAt`, а `action` бывает `.upsert`, `.delete`, `.reset` [S2].
- В `MemoryRepository` есть модель `MemoryEventRecord`, которая сериализует эти поля в таблицу `memory_events` [S1].
- Для `MemoryEntry` есть `MemoryEntryRecord` и обратное преобразование из записи БД в `MemoryEntry` [S1].
- В `Agent` видно, что при необходимости запись памяти обновляется через `memoryRepository.upsertEntry(...)`, например для long-term memory [S3].

Но в предоставленном контексте нет самого кода методов `MemoryRepository.upsertEntry` или логики, которая именно:
1. обновляет существующий entry,
2. и одновременно пишет соответствующий event.

Поэтому точно описать механизм обновления и фиксации изменения нельзя — в контексте этого нет [S1][S3].

Sources:
- `AIAdvent/App/MemoryRepository.swift` — section `init(entry: MemoryEntry, id: String? = nil, createdAt: TimeInterval? = nil) {`
- `AIAdvent/App/MemoryModels.swift` — section `init(`
- `AIAdvent/App/Agent.swift` — section `private func reloadMemory() throws {`
- `MEMORY_LAYERS_PLAN.md` — section `План реализации memory layers / Что есть сейчас`

Judge: Частично верно: ответ упоминает раздельное хранение entry и event, модель MemoryEvent и наличие upsertEntry, но не отвечает на вопрос по сути. Он прямо признаёт, что не знает, как именно происходит обновление и фиксация, хотя ожидается конкретика: поиск по layer/branchID/key в GRDB-транзакции, сохранение record и добавление MemoryEvent с action upsert.

## Q06. Какие параметры Wikipedia API формирует WikipediaSearchClient.search и как метод сортирует raw_pages по полю index?

**Expectation:** Используется Wikipedia API action=query с generator=search, extracts и info; endpoint зависит от language, результаты сортируются по index.

**Expected sources:** `MCPServer/src/research_mcp_server/search_client.py`

**Retrieved:** [S1] `MCPServer/tests/test_search_client.py` (0.5099), [S2] `MCPServer/src/research_mcp_server/search_client.py` (0.4944), [S3] `MCP_RESEARCH_PIPELINE_PLAN.md` (0.4897), [S4] `MCPServer/src/research_mcp_server/server.py` (0.4566)

### Without RAG — 0/2

Я не вижу в сообщении сам код `WikipediaSearchClient`, поэтому не могу честно назвать **точно** все параметры, которые формирует именно `WikipediaSearchClient.search`, без риска выдумать.

Если речь про типичный вызов Wikipedia API для поиска, то обычно он собирает параметры вроде:

- `action=query`
- `list=search`
- `srsearch=<query>`
- `format=json`
- иногда `srlimit=<limit>`
- иногда `srprop=...`

Но это нужно подтвердить по вашему исходнику.

Что касается сортировки `raw_pages` по полю `index`:

- обычно `raw_pages` сортируют по возрастанию `index`
- то есть страницы с меньшим `index` идут раньше

Например, в Python это обычно выглядит так:

```python
raw_pages.sort(key=lambda page: page["index"])
```

или:

```python
sorted(raw_pages, key=lambda page: page["index"])
```

Если хотите, пришлите код `WikipediaSearchClient.search`, и я точно разберу:
1. какие параметры он формирует,
2. как именно сортирует `raw_pages`,
3. и есть ли там нюансы вроде `reverse=True`, `None`-значений или кастомного ключа.

Judge: Ответ не соответствует ожидаемому: вместо generator=search, extracts и info указан типичный, но неверный для этого вопроса набор параметров (list=search), а про endpoint по языку вообще не сказано. Сортировка по index описана лишь как общее предположение, без подтверждения из кода.

### With RAG — 2/2

`WikipediaSearchClient.search` формирует запрос к Wikipedia API с такими параметрами: `action=query`, `generator=search`, `gsrsearch=query`, `gsrlimit=str(limit)`, `prop=extracts|info`, `exintro=1`, `explaintext=1`, `exchars=1200`, `inprop=url`, `redirects=1`, `format=json`, `formatversion=2` [S2].

Метод затем берет `payload.get("query", {}).get("pages", [])`, проверяет, что это список, и сортирует `raw_pages` по `page.get("index", 10**9)` в порядке возрастания. То есть страницы без `index` уходят в конец из-за значения по умолчанию `10**9` [S2]. В тесте это подтверждается тем, что страница с `index: 1` идет перед страницей с `index: 2` [S1].

Sources:
- MCPServer/src/research_mcp_server/search_client.py — search_client
- MCPServer/tests/test_search_client.py — test_search_client

Judge: Совпадает с ожиданием: указаны параметры Wikipedia API с action=query, generator=search, extracts и info, а также отмечено, что endpoint зависит от language. Сортировка raw_pages по index описана корректно по возрастанию.

## Q07. Как AIAdventDesktopView строит sidebar Section Memory Layers с Toggle для MemoryLayer.allCases и открывает Memory sheet?

**Expectation:** В sidebar секции Memory Layers есть toggle для каждого MemoryLayer; отдельное окно открывается кнопкой Open Memory или toolbar-кнопкой Memory.

**Expected sources:** `AIAdvent/Mac/AIAdventDesktopView.swift`

**Retrieved:** [S1] `AIAdvent/App/MemoryLayersView.swift` (0.5764), [S2] `AIAdvent/Mac/AIAdventDesktopView.swift` (0.5448), [S3] `MEMORY_LAYERS_PLAN.md` (0.5290), [S4] `AIAdvent/App/AIAdventRequestView.swift` (0.5255)

### Without RAG — 0/2

Я не вижу исходный код проекта, поэтому не могу точно сказать, **как именно** `AIAdventDesktopView` это делает в вашем приложении.

Если говорить **в общем по SwiftUI**, такой sidebar обычно строится так:

1. **Section в `List` / `Sidebar`**
   - В sidebar добавляют `Section("Memory Layers")`.
   - Внутри проходит `ForEach(MemoryLayer.allCases)`.

2. **Toggle для каждого слоя**
   - Для каждого `MemoryLayer` показывают `Toggle`.
   - Состояние берут из `@State`, `@Binding` или из `ObservableObject`:
     - `isOn: Binding<Bool>` для включения/выключения слоя.

3. **Открытие Memory sheet**
   - Используют `@State var showMemorySheet = false`.
   - На кнопку/строку/toolbar action ставят:
     - `showMemorySheet = true`
   - А сам sheet:
     - `.sheet(isPresented: $showMemorySheet) { MemoryView(...) }`

Примерно это выглядит так:

```swift
struct AIAdventDesktopView: View {
    @State private var showMemorySheet = false
    @State private var enabledLayers: Set<MemoryLayer> = []

    var body: some View {
        NavigationSplitView {
            List {
                Section("Memory Layers") {
                    ForEach(MemoryLayer.allCases, id: \.self) { layer in
                        Toggle(layer.title, isOn: Binding(
                            get: { enabledLayers.contains(layer) },
                            set: { isOn in
                                if isOn {
                                    enabledLayers.insert(layer)
                                } else {
                                    enabledLayers.remove(layer)
                                }
                            }
                        ))
                    }
                }
            }
            .toolbar {
                Button("Memory") {
                    showMemorySheet = true
                }
            }
        } detail: {
            Text("Detail")
        }
        .sheet(isPresented: $showMemorySheet) {
            MemoryView()
        }
    }
}
```

Если хотите, я могу:
- помочь **разобрать ваш конкретный код**, если вы вставите `AIAdventDesktopView`,
- или написать **готовую реализацию** sidebar + `Memory sheet` под ваш проект.

Judge: Does not describe the actual implementation in AIAdventDesktopView and only gives a generic SwiftUI example, which does not confirm the expected Memory Layers section, Open Memory button, or toolbar Memory button in the app.

### With RAG — 1/2

В `AIAdventDesktopView` sidebar и sheet для памяти устроены так:

- В toolbar есть кнопка **Memory** с иконкой `brain`, которая при нажатии ставит `isMemoryPresented = true` [S2].
- Ниже к `NavigationSplitView` привязан `.sheet(isPresented: $isMemoryPresented)`, внутри которого показывается `MemoryLayersView(viewModel: viewModel)` с заданным размером `frame(minWidth: 640, minHeight: 620)` [S2].

Что касается самого `sidebar`, в показанном фрагменте есть только начало его структуры: `List` с секциями `Request` и `MCP` [S2]. Полный код `Section("Memory Layers")` и `Toggle` для `MemoryLayer.allCases` в предоставленном контексте отсутствует, поэтому точно описать, как именно он строится, нельзя [S2].  

Дополнительно видно, что `MemoryLayersView` — это отдельный экран на SwiftUI, открываемый как sheet, где уже внутри есть набор секций, включая слои памяти [S1].

Sources:
- `AIAdvent/Mac/AIAdventDesktopView.swift` — `AIAdventDesktopView`
- `AIAdvent/App/MemoryLayersView.swift` — `MemoryLayersView`

Judge: Correctly identifies a toolbar Memory button opening a sheet and mentions MemoryLayersView, but it explicitly says the Memory Layers section with Toggle for MemoryLayer.allCases is not present in the provided context, so it fails to answer the sidebar part expected.

## Q08. Какие CLI entry points объявлены в Python package проекта?

**Expectation:** Объявлены aiadvent-research-mcp, aiadvent-documents-mcp, aiadvent-workspace-mcp, aiadvent-indexing-mcp и aiadvent-build-index.

**Expected sources:** `MCPServer/pyproject.toml`

**Retrieved:** [S1] `MCPServer/src/workspace_mcp_server/__init__.py` (0.4656), [S2] `AIAdvent/Modules/Core/Dependencies/Package.swift` (0.4323), [S3] `AIAdvent/Modules/Shared/CommonUIKit/Package.swift` (0.4282), [S4] `MCPServer/pyproject.toml` (0.4230)

### Without RAG — 0/2

Я не вижу сам проект или его файлы, поэтому не могу точно сказать, какие CLI entry points объявлены.

Чтобы это определить, обычно смотрят в одном из мест:

- `pyproject.toml`:
  - `[project.scripts]`
  - `[project.entry-points.console_scripts]`
- `setup.py` / `setup.cfg`:
  - `entry_points={"console_scripts": ...}`
- иногда `setup.cfg`:
  - `[options.entry_points]`

Если хотите, пришлите содержимое `pyproject.toml` или `setup.py/setup.cfg`, и я сразу перечислю все CLI entry points.

Judge: Не отвечает на вопрос по существу и не перечисляет CLI entry points; содержит лишь общие указания, где их искать.

### With RAG — 2/2

В Python package проекта в разделе `[project.scripts]` объявлены следующие CLI entry points [S4]:

- `aiadvent-research-mcp = "research_mcp_server.server:main"`
- `aiadvent-documents-mcp = "documents_mcp_server.server:main"`
- `aiadvent-workspace-mcp = "workspace_mcp_server.server:main"`
- `aiadvent-indexing-mcp = "indexing_mcp_server.server:main"`
- `aiadvent-build-index = "indexing_mcp_server.cli:main"`

Sources:
- `MCPServer/pyproject.toml` — section `build-system` / `project.scripts` [S4]

Judge: Точно перечисляет все ожидаемые CLI entry points и соответствует эталонному ответу по полноте и фактической корректности.

## Q09. Каковы значения chunking по умолчанию для fixed и structural стратегий?

**Expectation:** Fixed size — 220 слов с overlap 40; structural max — 320 слов с overlap 30.

**Expected sources:** `AIAdvent/Mac/DocumentIndexSettingsStore.swift`, `MCPServer/src/indexing_mcp_server/models.py`

**Retrieved:** [S1] `DOCUMENT_INDEXING_PLAN.md` (0.5485), [S2] `DOCUMENT_INDEXING_TEST_CASES.md` (0.4620), [S3] `MCPServer/src/indexing_mcp_server/models.py` (0.4547), [S4] `MCPServer/src/indexing_mcp_server/chunkers.py` (0.4337)

### Without RAG — 0/2

Не знаю: в вашем контексте не указано, о каком именно проекте, библиотеке или системе идет речь.  
Значения chunking по умолчанию для `fixed` и `structural` могут сильно отличаться в разных инструментах.

Если скажете, для какого именно проекта/пакета/настроек это вопрос, я отвечу точно.

Judge: Fails to answer the question and gives a generic non-answer, despite the expectation specifying exact default values.

### With RAG — 2/2

По умолчанию значения такие:

- **fixed**: размер чанка **220 слов**, overlap **40 слов** [S1][S3]
- **structural**: максимальный размер **320 слов**, overlap **30 слов** [S1][S3]

Также в коде есть валидация, что размер должен быть больше overlap [S3][S4].

Sources:
- `DOCUMENT_INDEXING_PLAN.md` — section “План Day 21: локальная индексация документов / Метаданные чанка” [S1]
- `MCPServer/src/indexing_mcp_server/models.py` — section `models` [S3]
- `MCPServer/src/indexing_mcp_server/chunkers.py` — section `def __init__(self, size_words: int = 220, overlap_words: int = 40) -> None:` [S4]

Judge: Matches the expected defaults exactly: fixed = 220 words with overlap 40, structural max = 320 words with overlap 30. Extra detail does not affect correctness.

## Q10. В каком формате embeddings сохраняются в локальном SQLite-индексе?

**Expectation:** Нормализованные векторы сохраняются как little-endian Float32 BLOB; рядом хранятся dimension и vector_norm.

**Expected sources:** `MCPServer/src/indexing_mcp_server/storage.py`

**Retrieved:** [S1] `MCPServer/src/indexing_mcp_server/storage.py` (0.5586), [S2] `DOCUMENT_INDEXING_PLAN.md` (0.5139), [S3] `README.md` (0.4783), [S4] `MCPServer/src/indexing_mcp_server/__init__.py` (0.4288)

### Without RAG — 0/2

Обычно в локальном SQLite-индексе embeddings сохраняются **не как “настоящий” тип SQLite**, а как **BLOB** или как **JSON-массив чисел**, в зависимости от реализации.

Но **проект-специфический формат я не знаю без контекста** — это зависит от конкретного приложения/библиотеки, которая создает индекс.

Если речь о типичном варианте, то встречаются такие схемы:

- **BLOB**  
  Вектор сериализуется в байты, например `float32`/`float64` через `numpy.tobytes()`.

- **TEXT/JSON**  
  Вектор хранится как строка вида `[0.12, -0.03, ...]`.

- **Отдельные float-колонки**  
  Реже, если размерность небольшая.

Если хотите, я могу подсказать, **как быстро проверить формат прямо в вашем SQLite-файле** — например, через `PRAGMA table_info(...)` и просмотр нескольких записей.

Judge: Не соответствует ожидаемому формату: ответ говорит лишь в общем виде о BLOB/JSON и подчеркивает отсутствие контекста, но не указывает нужные детали — little-endian Float32 BLOB, нормализацию, а также поля dimension и vector_norm.

### With RAG — 2/2

Embeddings в локальном SQLite-индексе сохраняются как `BLOB` с векторами в формате little-endian `Float32`, при этом векторы нормализуются перед сохранением [S3]. В схеме SQLite для `embeddings` поле хранения называется `vector_blob` типа `BLOB`, а также сохраняются `dimension` и `vector_norm` [S1].

Sources:
- MCPServer/src/indexing_mcp_server/storage.py — storage [S1]
- README.md — AI Advent — Day 21: индексация документов / Что реализовано / Fixed-size chunking [S3]

Judge: Полностью совпадает с ожидаемым ответом: указаны little-endian Float32 BLOB, нормализация векторов и рядом хранящиеся dimension и vector_norm.
