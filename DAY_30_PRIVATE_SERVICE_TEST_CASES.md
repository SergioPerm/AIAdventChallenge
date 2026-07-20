# День 30 — тест-кейсы приватного LLM-сервиса

## Предусловия

- На Mac работает Ollama и доступна `day30-qwen3-chat`.
- `PrivateLLMService` запущен на `127.0.0.1:8088`.
- Mac и iPhone подключены к одному tailnet; `tailscale serve status` показывает
  private HTTPS URL.
- Для API сохранён `SERVICE_API_KEY` (не показывать его в видео и скриншотах).

| ID | Проверка | Шаги | Ожидаемый результат |
| --- | --- | --- | --- |
| D30-01 | Локальное здоровье | `curl http://127.0.0.1:8088/healthz` | `status: ok`, `ollama: reachable`, разрешённая модель доступна. |
| D30-02 | Private HTTPS с iPhone | Включить Tailscale на iPhone, открыть URL из `tailscale serve status`. | Открывается Web UI; без VPN/private tailnet URL недоступен. |
| D30-03 | Чат | В UI ввести ключ, отправить «Ответь ровно: сервис готов». | Модель отвечает обычным текстом, не JSON; в логах `[DAY30_SERVICE] chat success`. |
| D30-04 | API authentication | Отправить `POST /v1/chat/completions` без ключа, затем с `X-API-Key`. | Сначала `401`, затем `200`. |
| D30-05 | Model allow-list | В API запросить произвольную модель вне `ALLOWED_MODELS`. | `400`, Ollama не вызывается. |
| D30-06 | Max output | Запросить `max_tokens: 10000`. | Прокси ограничивает значение до `MAX_OUTPUT_TOKENS` (384). |
| D30-07 | Input limit | Отправить body больше `MAX_INPUT_BYTES`. | `413` с понятным текстом. |
| D30-08 | Rate limit | Сделать 21 быстрый запрос за минуту с одного клиента. | 21-й получает `429` и `Retry-After`; `/metrics` увеличивает `rate_limited`. |
| D30-09 | Очередь/стабильность | Выполнить `./scripts/smoke.sh` (5 параллельных запросов). | Не более двух активных генераций, остальные завершаются через очередь; сервис и Ollama не падают. |
| D30-10 | Отключение доступа | Выполнить `tailscale serve reset`, попробовать URL с iPhone. | Remote URL больше не проксирует сервис; localhost продолжает работать. |

## Сценарий видео (3–5 минут)

1. Показать схему: iPhone → Tailscale HTTPS → FastAPI → localhost Ollama.
2. Показать `ollama list`, затем `curl /healthz`.
3. На iPhone открыть private URL, ввести ключ вне кадра и получить ответ.
4. Показать один авторизованный `curl /v1/chat/completions` и `401` без ключа.
5. Запустить `scripts/smoke.sh`, показать `/metrics` и логи `[DAY30_SERVICE]`.
6. Показать `tailscale serve reset` как доказательство управляемого private access.
