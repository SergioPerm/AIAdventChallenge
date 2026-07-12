#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${PRIVATE_LLM_URL:-http://127.0.0.1:8088}"
API_KEY="${SERVICE_API_KEY:?Set SERVICE_API_KEY before running this script}"
MODEL="${PRIVATE_LLM_MODEL:-day30-qwen3-chat}"

echo "== health =="
curl --fail --silent --show-error "$BASE_URL/healthz"
echo

echo "== models (authenticated) =="
curl --fail --silent --show-error -H "X-API-Key: $API_KEY" "$BASE_URL/v1/models"
echo

payload() {
  printf '{"model":"%s","messages":[{"role":"user","content":"Reply with exactly: local service is ready"}],"max_tokens":24,"temperature":0.1,"seed":42}' "$MODEL"
}

echo "== 5 concurrent requests (the service accepts two and queues the rest) =="
for _ in 1 2 3 4 5; do
  (curl --fail --silent --show-error -o /dev/null -w 'HTTP %{http_code} %{time_total}s\n' \
    -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" \
    -d "$(payload)" "$BASE_URL/v1/chat/completions") &
done
wait

echo "== metrics (authenticated) =="
curl --fail --silent --show-error -H "X-API-Key: $API_KEY" "$BASE_URL/metrics"
echo
