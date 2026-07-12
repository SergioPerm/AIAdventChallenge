# День 30 — результаты приватного LLM-сервиса

Заполняется после подключения Tailscale и проверки с iPhone.

| Метрика | Результат |
| --- | --- |
| Host / model | Mac M4 Pro / `day30-qwen3-chat` (Q4_K_M) |
| Private transport | Tailscale Serve HTTPS: `https://workm4.tail79d7ed.ts.net` (tailnet only) |
| Ollama bind | `127.0.0.1:11434` |
| Service bind | `127.0.0.1:8088` |
| API authentication | Passed: `401` without key; authorized request `200` |
| Local health check | Passed: Ollama reachable; both `day29-qwen3-rag` and `qwen3:8b` discovered |
| Persistent macOS service | Passed: `com.aiadvent.private-llm` LaunchAgent is `running` |
| iPhone HTTPS chat | Pending physical-device confirmation |
| HTTPS API through tailnet | Passed: health, authorized completion and metrics returned successfully |
| 5 concurrent requests | Passed: 5/5 `HTTP 200`, 0.39–1.08 s; no service/Ollama failure |
| Rate-limit response | Pending |
| Max input / output limits | Pending |
| Stability / resource note | Pending |

## Chat prompt correction

- The initial service default, `day29-qwen3-rag`, intentionally had a strict
  RAG system prompt requiring JSON with citations. That contract is unsuitable
  for the Day 30 general mobile chat and caused JSON to appear in the UI.
- Created `day30-qwen3-chat` from the same `qwen3:8b` Q4_K_M base and the same
  optimized parameters, but with a plain-text user-facing system prompt.
- Made it the first/default allowed model and restarted the persistent service.
  Tailnet HTTPS verification returned `Столицей Франции является Париж.` as
  normal text.
- Removed `day29-qwen3-rag` from the Day 30 service allow-list so it cannot be
  selected accidentally in the mobile UI. The model remains installed for the
  macOS Day 28 RAG mode.

## Local verification (12 July 2026)

- The verified request to `day29-qwen3-rag` with `temperature: 0.1`,
  `max_tokens: 24`, `seed: 42` and `reasoning_effort: none` returned exactly
  `service ready` in about 0.29 s after warm-up.
- `pytest -q`: 2 passed (rate limiter and bounded generation queue).
- The Tailscale package download completed, but the macOS installer stopped at
  the required `sudo` password. **Resolved afterwards:** the user installed the
  app, joined the tailnet and enabled Tailscale Serve.
- The current deployment is a launchd runtime copy in
  `~/Library/Application Support/AIAdventPrivateLLMService`, which avoids macOS
  background privacy restrictions on `~/Documents`. The `.env` files are
  permission `600`; the API key was not printed in test output.

## Evidence to add

- `tailscale serve status` with hostname only (no API key);
- `curl /healthz` output;
- `scripts/smoke.sh` output;
- `/metrics` output;
- screenshot of the iPhone web UI with no secret visible.
