# AIAdvent Day 30 — private local LLM service

This service places a small authenticated HTTP API and web chat in front of
local Ollama. It is intentionally separate from the macOS app: the Mac keeps
using Apple Silicon for inference, while a phone reaches the chat only through
the private Tailscale network.

```text
iPhone / Mac browser -- HTTPS via Tailscale Serve --> FastAPI :8088 --> Ollama :11434
                                                       127.0.0.1 only       127.0.0.1 only
```

## What is protected

- `/v1/chat/completions`, `/v1/models`, and `/metrics` require `X-API-Key` or
  `Authorization: Bearer <key>`.
- The API accepts only models in `ALLOWED_MODELS`, a maximum 32 KB payload,
  20 messages, 384 generated tokens and 90 seconds per request by default.
- It allows 20 requests per minute per client IP, two active generations, and
  at most four waiting generations. A full queue returns `503`; rate limiting
  returns `429` with `Retry-After`.
- The application logs metadata only (model, status, latency): it does not log
  the prompt or the API key.
- Ollama must remain on `127.0.0.1`. Do **not** set `OLLAMA_HOST=0.0.0.0`.
- `day29-qwen3-rag` is deliberately not in the Day 30 allow-list because its
  strict citation contract returns JSON. Keep using it inside the macOS Day 28
  RAG mode; Day 30 chat exposes `day30-qwen3-chat` and base `qwen3:8b`.

## Run locally on the Mac

Prerequisite: Ollama is running and `ollama list` shows `day30-qwen3-chat` (or
change `DEFAULT_MODEL` and `ALLOWED_MODELS`). Create the profile once with:

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject
ollama create day30-qwen3-chat -f Modelfile.day30-chat
```

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/PrivateLLMService
cp .env.example .env
openssl rand -hex 32
# Paste the generated value as SERVICE_API_KEY in .env.

python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -e .
set -a; source .env; set +a
uvicorn app.main:app --host 127.0.0.1 --port 8088
```

From another terminal verify the local service:

```bash
curl http://127.0.0.1:8088/healthz
set -a; source .env; set +a
./scripts/smoke.sh
```

The local web UI is at `http://127.0.0.1:8088`. Enter the API key manually;
the browser stores it only in the current tab session, not in a URL or cookie.

### Start automatically after login (optional)

After the manual run works, deploy a runtime copy under `~/Library/Application
Support` and install the included LaunchAgent. This location avoids macOS
privacy restrictions that can prevent a background agent from reading a project
inside `~/Documents`. It still binds only to localhost and reads the key from
the ignored `.env` file.

```bash
cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/PrivateLLMService
chmod +x scripts/run-local.sh
RUNTIME="$HOME/Library/Application Support/AIAdventPrivateLLMService"
mkdir -p "$RUNTIME"
rsync -a --delete --exclude .venv --exclude __pycache__ --exclude .pytest_cache ./ "$RUNTIME/"
python3 -m venv "$RUNTIME/.venv"
"$RUNTIME/.venv/bin/python" -m pip install -e "$RUNTIME"
cp launchd/com.aiadvent.private-llm.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.aiadvent.private-llm.plist
launchctl kickstart -k gui/$(id -u)/com.aiadvent.private-llm
curl http://127.0.0.1:8088/healthz
```

Logs are in `/tmp/aiadvent-private-llm.log` and
`/tmp/aiadvent-private-llm-error.log`. To stop and remove auto-start:

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.aiadvent.private-llm.plist
rm ~/Library/LaunchAgents/com.aiadvent.private-llm.plist
```

## Tailscale setup: Mac + iPhone

Tailscale supplies encrypted access only to devices in your own tailnet. It is
not a public link; an iPhone must have the Tailscale app enabled and be logged
into the same approved tailnet. The web UI gets a private HTTPS address and
Ollama itself never becomes internet-accessible.

1. Install the [Tailscale macOS app](https://tailscale.com/download/mac) on the
   Mac and sign in. Approve the macOS network extension if requested.
2. Install the [Tailscale iPhone app](https://tailscale.com/download/ios), sign
   in to the same tailnet, and enable the VPN toggle.
3. In a Mac terminal, confirm that the Mac appears in the tailnet:

   ```bash
   tailscale status
   tailscale version
   ```

4. Start this service locally, as in the previous section. Keep its bind address
   as `127.0.0.1:8088`.
5. Publish only the local web service inside the tailnet:

   ```bash
   tailscale serve --https=443 http://127.0.0.1:8088
   tailscale serve status
   ```

   The status output gives the exact private HTTPS URL, typically
   `https://<mac-name>.<tailnet>.ts.net`. If Tailscale asks to enable HTTPS,
   approve it in the tailnet admin console.
6. On the iPhone, with Tailscale connected, open that exact URL in Safari. Enter
   `SERVICE_API_KEY`, choose the local model, and chat.

   To place the key in the Mac clipboard without printing it, run this in a
   local terminal and use Universal Clipboard or paste it directly where
   needed:

   ```bash
   cd /Users/sergiolechini/Documents/iOS/Projects/AIAdventProject/PrivateLLMService
   awk -F= '/^SERVICE_API_KEY=/{print $2}' .env | pbcopy
   ```

   The `.env` is intentionally gitignored and should have mode `600`:

   ```bash
   chmod 600 .env "$HOME/Library/Application Support/AIAdventPrivateLLMService/.env"
   ```
7. To remove remote access completely:

   ```bash
   tailscale serve reset
   ```

Never run `tailscale funnel` for this private service: Funnel makes a service
publicly reachable from the internet. `tailscale serve` is the private option.

## HTTP API example

Use the Tailscale URL on a phone or another approved device, or localhost from
the Mac:

```bash
curl --fail https://<mac-name>.<tailnet>.ts.net/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "X-API-Key: $SERVICE_API_KEY" \
  -d '{
    "model": "day30-qwen3-chat",
    "messages": [{"role": "user", "content": "Reply with one short sentence."}],
    "temperature": 0.1,
    "max_tokens": 80,
    "seed": 42
  }'
```

## Day 30 checks

```bash
set -a; source .env; set +a
chmod +x scripts/smoke.sh
./scripts/smoke.sh
```

The script checks health, authorization, five concurrent generations and
metrics. Use the test cases and results files at the repository root for the
presentation record.

## VPS deployment later

`docker-compose.vps.yml` is prepared for an Ubuntu VPS but is intentionally
not used on the Mac (native Ollama uses Apple Silicon). On a VPS, create `.env`,
run `docker compose -f docker-compose.vps.yml up -d --build`, then pull the
model inside the Ollama container and set `.env` to that exact model name:

```bash
docker compose -f docker-compose.vps.yml exec ollama ollama pull qwen3:8b
# Change DEFAULT_MODEL=qwen3:8b and ALLOWED_MODELS=qwen3:8b in .env.
```

The Mac-only profiles are built from `Modelfile.day29-q4` (citation RAG JSON)
and `Modelfile.day30-chat` (normal private chat). Copy the relevant file to a
CPU VPS and run `ollama create <profile-name> -f <Modelfile>` only if the slower
CPU latency is acceptable. Keep port 8088 loopback-only and put either
Tailscale Serve or a separately configured HTTPS reverse proxy in front of it.
