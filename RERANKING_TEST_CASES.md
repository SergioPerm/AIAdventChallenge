# Test cases Day 23: query rewrite, filtering and reranking

## Предусловия

- существует latest completed document index;
- запущен Ollama с `embeddinggemma`;
- Indexing MCP запущен из ветки `task/day23`;
- в приложении введён OpenAI API key;
- scheme `AIAdventMac` запущена заново после сборки.

## TC-01. Basic RAG regression

Выбрать `Basic RAG`, fixed strategy и top-K 4.

Ожидается:

- retrieval query равен исходному вопросу;
- query rewrite не вызывается;
- candidate K равен final top-K;
- threshold отсутствует;
- поведение соответствует Day 22;
- response содержит новые trace fields без изменения результата.

## TC-02. Query rewrite

Выбрать `Enhanced RAG` и задать вопрос с контекстной ссылкой или разговорной формулировкой.

Ожидается:

- выполняется отдельный OpenAI request без MCP tools;
- rewrite не содержит ответа или пояснений;
- identifiers, filenames и числа сохраняются;
- `original_query` и `retrieval_query` различимы в trace;
- генерация ответа получает исходный вопрос, а не rewrite;
- usage rewrite учитывается в общей статистике запроса.

## TC-03. Candidate K до фильтрации

Установить candidates 12 и final top-K 4.

Ожидается:

- SQLite возвращает не более 12 raw cosine candidates;
- `candidate_rank` отражает исходный cosine rank;
- candidate K не может быть меньше final top-K;
- supported диапазоны: candidate K 1…50, final top-K 1…12.

## TC-04. Similarity threshold

Повторить один запрос с threshold 0.35, 0.40, 0.45 и 0.50.

Ожидается:

- chunk проходит только при `similarity >= threshold`;
- причины отсечения содержат score и threshold;
- `post_threshold_count` уменьшается или остаётся прежним при повышении threshold;
- при пустом результате система не возвращается скрытно к Basic RAG;
- ответ честно сообщает, что контекст отсутствует.

## TC-05. Heuristic reranker

Использовать запрос с точными type/function names.

Ожидается:

- для каждого прошедшего chunk рассчитаны cosine, lexical и metadata score;
- final score соответствует формуле `0.85 × cosine + 0.10 × lexical + 0.05 × metadata`;
- релевантный identifier может поднять candidate с меньшим cosine;
- ties детерминированно разрешаются candidate rank и chunk ID.

## TC-06. Source diversity

Подобрать вопрос, где несколько top cosine chunks принадлежат одному Markdown-файлу.

Ожидается:

- сначала выбирается лучший chunk каждого source;
- повторный chunk source добавляется только при нехватке уникальных sources;
- удалённые из-за final top-K chunks имеют отдельную причину, отличную от threshold failure.

## TC-07. UI trace

После Enhanced RAG запроса проверить `Last Retrieval`.

Ожидается:

- видны original и rewritten query;
- показан flow candidates → passed → final;
- финальные cards показывают cosine, lexical, metadata и final score;
- `Filtered out` показывает candidate rank, source и причину;
- raw embedding vectors и API key не отображаются.

## TC-08. Persistence

Установить Enhanced RAG, structural strategy, candidate K 16, final K 6 и threshold 0.42. Перезапустить приложение.

Ожидается восстановление всех значений из `UserDefaults`.

## TC-09. Basic vs Enhanced evaluation

Открыть `Reranking Evaluation` и запустить 10 вопросов.

Ожидается:

- для вопроса выполняются Basic answer, rewrite, Enhanced answer и blind judge;
- judge получает ответы A/B в чередующемся порядке;
- отображаются expectations и expected sources;
- отдельно считаются source coverage Basic и Enhanced;
- видны rewrite, candidate/filter counts, paired answers и judge reasons;
- экспорт не содержит API key.

## TC-10. Threshold calibration

На tracked control set проверить retrieval-only grid.

Ожидаемый контрольный результат текущего индекса:

| Threshold | Expected sources |
|---:|---:|
| 0.35 | 9/11 |
| 0.40 | 9/11 |
| 0.45 | 8/11 |
| 0.50 | 3/11 |

Изменение corpus или embedding model может изменить эти числа и требует повторной калибровки.

## TC-11. Ошибки

Проверить:

- OpenAI API key отсутствует;
- rewrite возвращает пустой текст;
- Ollama недоступен;
- embedding model отсутствует;
- candidate K меньше final K;
- latest completed index отсутствует;
- dimension query embedding не совпадает с индексом.

Каждая ошибка должна быть явной. Старый completed index и история не повреждаются.

## TC-12. Регрессия

```bash
cd MCPServer
.venv/bin/uv run --extra dev pytest -q
```

```bash
DEVELOPER_DIR=/Applications/Xcode26_5.app/Contents/Developer \
  xcodebuild -quiet \
  -project AIAdvent.xcodeproj \
  -scheme AIAdventMac \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

```bash
cd MCPServer
.venv/bin/python scripts/smoke_multi_server.py
```

Ожидается:

- все Python tests проходят;
- Swift RAG smoke проходит;
- macOS и iOS targets собираются;
- real HTTP smoke проверяет Basic и Enhanced retrieval;
- Day 22 comparison остаётся доступным.

## Критерий приёмки

Задача принята, если пользователь может сравнить Basic и Enhanced RAG на одном вопросе, увидеть rewrite, top-K до/после, threshold, score breakdown и причины фильтрации, а окно evaluation сравнивает оба режима на 10 вопросах.
