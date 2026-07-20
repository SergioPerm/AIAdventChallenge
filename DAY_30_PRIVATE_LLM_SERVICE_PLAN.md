# День 30 — локальная LLM как приватный сервис: план

## Цель

Развернуть приватный сервис с чатом к локальной LLM:

```text
Browser → HTTPS Web UI → private API → Ollama → local model
```

Сервис должен быть доступен по сети, ограничивать доступ/API-нагрузку и
работать стабильно при нескольких одновременных запросах. Результат: код,
инструкция развёртывания и короткий видеосценарий.

## Рекомендация по инфраструктуре

### Вариант A — рекомендованный: домашний Mac M4 Pro

Текущий Mac уже запускает `qwen3:8b` Q4_K_M быстро и с GPU Apple Silicon.
Разворачиваем сервис на нём, а наружный доступ даём через Tailscale или
Cloudflare Tunnel. Это:

- не добавляет ежемесячную стоимость GPU;
- не переносит модель и project/RAG-данные в чужой дата-центр;
- даёт лучшую скорость для нашей 8B-модели;
- подходит под формулировку «домашний сервер».

Для частного доступа предпочтителен Tailscale: UI/API не открывается всему
интернету. Для публичной демо-ссылки — HTTPS tunnel плюс авторизация.

### Вариант B — дешёвый европейский CPU-VPS

Подходит для Day 30 как автономный сервис, но не для быстрой 8B-инференции:
Ollama будет генерировать на CPU. Рекомендуемый старт — **Contabo Cloud VPS
30** в EU: 8 vCPU, 24 GB RAM, 200 GB NVMe за €14/мес. Это достаточный объём для
`qwen3:8b` Q4_K_M, Docker и UI, но latency нужно измерить; для комфортного
публичного чата лучше ограничить модель `qwen3:4b` или держать M4 дома.

Альтернативы:

| Provider | Конфигурация | Ориентир цены | Для чего подходит |
| --- | --- | ---: | --- |
| Contabo, EU | 8 vCPU / 24 GB / 200 GB NVMe | €14/мес | Самый бюджетный CPU-вариант для полного прототипа |
| OVHcloud, EU | 8 vCore / 24 GB / 200 GB NVMe | от $23.37/мес | CPU-вариант с включёнными backup и anti-DDoS |
| Hetzner Cloud, DE/FI | CX/CPX shared-vCPU plans | от €15.99 / €35.49 | Хорош для API/UI; RAM/CPU конкретного тарифа проверить перед заказом |
| Scaleway, Paris/Warsaw | L4 GPU 24 GB | €0.79/час, ~€575/мес | Быстрый GPU, но не «дешёвый» 24/7 VPS |

Цены могут меняться и указаны без VAT там, где это указывает провайдер.
Перед покупкой проверить регион, RAM, IPv4, стоимость backup и актуальную цену
в личном кабинете.

### Рекомендованное решение для Day 30

1. Начать с **Contabo VPS 30 в Германии/Финляндии/Польше** только если нужен
   автономный удалённый сервер прямо сейчас и устраивает CPU latency.
2. Если важна скорость `qwen3:8b`, развернуть полный сервис на **Mac M4 Pro**;
   VPS использовать позднее только как reverse-proxy/UI, либо не использовать.
3. Не покупать GPU-VPS для постоянного Day 30: он непропорционально дорог.
   GPU можно взять почасово на Scaleway только для benchmark/demo.

## Архитектура сервиса

```text
Internet / Tailscale
        │ HTTPS
        ▼
Tailscale Serve (private tailnet HTTPS)
        │
        ▼
FastAPI service (private-llm-service)
  ├── /healthz
  ├── /v1/chat/completions
  ├── /metrics (authenticated)
  └── static Web UI
        │ localhost only
        ▼
Ollama :11434 → qwen3:8b or day29-qwen3-rag
```

### Код Day 30

Создать отдельную папку `PrivateLLMService/`:

- `app/main.py` — FastAPI proxy, health check и static UI;
- `app/ollama.py` — async client к localhost Ollama;
- `app/limits.py` — in-memory token bucket / concurrency semaphore;
- `app/settings.py` — env-based configuration;
- `web/` — минимальный HTML/CSS/JS chat UI;
- `Dockerfile`, `docker-compose.vps.yml`, launchd template;
- `.env.example`, `README.md`, `tests/`;
- `scripts/smoke.sh` — health/API/concurrency smoke test.

Web UI намеренно простой:

- поле сообщения;
- список сообщений;
- выбор доступной локальной модели;
- streaming-indicator;
- статусы «connected», «queued», «rate limited», «model unavailable»;
- без хранения сообщений по умолчанию.

## Безопасность и ограничения

1. Ollama и FastAPI слушают только `127.0.0.1`; Tailscale Serve публикует
   FastAPI только внутри tailnet через HTTPS.
2. API требует `X-API-Key`/Bearer token из переменной окружения.
3. UI дополнительно защищается basic auth или одноразовым shared access token.
4. Rate limit: стартово 20 запросов/мин на IP и 2 параллельные генерации на
   сервис; возвращать HTTP `429` с `Retry-After`.
5. Ограничение payload: 32 KB, max input messages и max output tokens;
   context cap берётся из модели/Day 29 profile.
6. Timeouts: 90 секунд генерации, отмена задачи при disconnect клиента.
7. Логи не содержат API key; prompt logging отключён по умолчанию. Ротация
   access logs и firewall `ufw` обязательны.
8. SSH: только ключи, root login/password login выключены, unattended updates
   включены, backup конфигурации/volumes включён.

## Этапы реализации

1. **Локальная сборка**
   - Создать сервис, Web UI, Docker Compose и тесты.
   - Подключить текущий `qwen3:8b`/`day29-qwen3-rag` через localhost API.
   - Проверить `curl`, браузер, streaming и обработку ошибок.

2. **Нагрузочные ограничения**
   - Реализовать API key, rate limit и concurrency queue.
   - Добавить health/readiness endpoints и минимальные metrics.
   - Выполнить 5–10 параллельных запросов, проверить HTTP 429, отсутствие
     падения Ollama и восстановление очереди.

3. **Подготовка VPS или Mac**
   - Ubuntu 24.04 LTS, Docker Engine + Compose plugin, UFW.
   - Создать отдельного non-root deploy user.
   - Установить Ollama и pull нужной модели.
   - Настроить persistent `ollama` и `private-llm-service` через Docker Compose.

4. **Публикация и HTTPS**
   - Подключить домен/subdomain к VPS, либо Tailscale/Tunnel для Mac.
   - Настроить Tailscale Serve и private HTTPS.
   - Провести external smoke с другого устройства/сети.

5. **Проверка Day 30**
   - Доступ к UI и `/v1/chat/completions` по сети.
   - 10 последовательных и 5 параллельных запросов.
   - Проверить rate limit, input/max-output/context limits, restart persistence.
   - Измерить latency, success rate и память `ollama ps`/Docker stats.

6. **Артефакты**
   - `DAY_30_PRIVATE_SERVICE_TEST_CASES.md`;
   - `DAY_30_PRIVATE_SERVICE_RESULTS.md`;
   - deployment README;
   - 3–5 минут видео: архитектура → UI → HTTP API → параллельные запросы →
     rate limit → приватность/Ollama localhost.

## Статус реализации (12 июля 2026)

- [x] Созданы FastAPI proxy, Web UI, API key, model allow-list, payload/output
  limits, rate limit, очередь из двух генераций, `/healthz` и `/metrics`.
- [x] Добавлены Docker Compose шаблон для VPS, smoke script, unit tests,
  test cases и results template.
- [x] Локально проверены Ollama health, авторизованный OpenAI-compatible chat
  с `day29-qwen3-rag`, `401` без ключа и 5 параллельных запросов (все `200`).
- [x] Установлены Tailscale, вход в tailnet и Tailscale Serve; private HTTPS
  endpoint проверен авторизованным запросом к модели.
- [x] Настроен persistent launchd runtime вне `~/Documents`, чтобы macOS
  privacy controls не блокировали background service.
- [x] Для general chat добавлена `day30-qwen3-chat`: те же Q4-параметры, но
  plain-text prompt вместо строгого RAG JSON контракта Day 29.
- [ ] Открыть Web UI с iPhone в том же tailnet и заполнить physical-device
  evidence / записать видео.

## Как дать доступ после покупки VPS

После регистрации VPS не передавать пароль в чат. Достаточно:

1. Создать Ubuntu 24.04 сервер и указать публичный SSH key в панели провайдера.
2. Создать временного deploy user с `sudo` и key-only SSH.
3. Передать IP/hostname, SSH user и подтвердить, что наш публичный key добавлен.
4. Я выполню in-scope установку Docker, Ollama, сервис, firewall, HTTPS и
   проверки. Внешние действия с доменом/оплатой/созданием аккаунта останутся
   за вами.

Если сервер будет на домашнем Mac, вместо SSH понадобится только решение:
Tailscale (приватный доступ) или Cloudflare Tunnel (демо из интернета).

## Критерии готовности

- приватный HTTPS Web UI чатится с локальной моделью;
- OpenAI-compatible HTTP API доступен авторизованному клиенту по сети;
- Ollama не открыт напрямую наружу;
- несколько запросов не валят сервис, rate limit и очередь работают;
- context/max-output/input limits возвращают понятные ошибки;
- есть воспроизводимый deployment code, инструкция, test results и видео.

## Источники для выбора VPS

- [Contabo EU VPS](https://contabo.com/en/locations/europe/)
- [OVHcloud VPS](https://www.ovhcloud.com/en/vps/)
- [Hetzner price adjustment / current cloud prices](https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/)
- [Scaleway GPU pricing](https://www.scaleway.com/en/pricing/gpu/)
