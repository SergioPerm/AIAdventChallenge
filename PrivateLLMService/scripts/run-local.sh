#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "Missing $ROOT/.env. Copy .env.example and set SERVICE_API_KEY first." >&2
  exit 1
fi

if [[ ! -x .venv/bin/python ]]; then
  echo "Missing Python environment. Run the local setup steps in README.md first." >&2
  exit 1
fi

set -a
source .env
set +a
exec .venv/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8088
