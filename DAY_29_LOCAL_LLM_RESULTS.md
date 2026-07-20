# День 29 — результат оптимизации

## Optimized profile

Создана локальная модель `day29-qwen3-rag` из существующего `qwen3:8b`.
Квантовка исходника сохранена: `Q4_K_M`. Это runtime-профиль, а не повторное
переквантование Q4-артефакта.

```text
temperature 0.1
num_ctx 8192
num_predict 384
top_k 20
top_p 0.90
repeat_penalty 1.05
seed 42
```

## Prompt

Day 29 использует grounded JSON prompt: каждый factual claim должен иметь
inline citation, evidence quote должен быть дословной подстрокой retrieved
chunk, citation label не повторяется, а неподтверждённые claims удаляются на
repair.

## Benchmark status

Smoke test optimized профиля выполнен через OpenAI-compatible HTTP API:

- model: `day29-qwen3-rag`;
- request: temperature `0.1`, max tokens `64`, seed `42`,
  `reasoning_effort = none`;
- response: `Париж`, HTTP `200`, completion `4` tokens;
- wall latency: `0.24 s` на коротком запросе;
- `ollama ps`: `5.6 GB`, `100% GPU`, context `8192`.

Полный baseline/optimized benchmark TC-01…TC-07 нужно запускать с одним
completed SQLite index, одинаковыми query/retrieval strategy/top-K и минимум
тремя повторами.

| Profile | Model | Quality | Median total | P95 total | Memory | Stability |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | `qwen3:8b` / Q4_K_M | pending | pending | pending | pending | pending |
| Day 29 | `day29-qwen3-rag` / Q4_K_M | smoke passed | 0.24 s* | pending | 5.6 GB / 100% GPU | smoke passed |

\* Короткий non-RAG smoke prompt; это не итоговая RAG-медиана.
