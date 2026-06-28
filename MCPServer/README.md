# AIAdvent Tech Radar MCP Server

Local FastMCP server that monitors Hacker News on a persistent schedule, stores history in SQLite, and exposes aggregated technology digests to the AIAdvent agent.

The server does not require an external API token. It contains no GitHub tools.

## What it does

- collects Hacker News top and new stories every 15 minutes by default;
- filters titles by configurable technology topics;
- stores stories, score/comment snapshots, runs, configuration, and digests in SQLite;
- calculates score/comment growth and story momentum;
- persists a 24-hour digest every 6 hours by default;
- restores the schedule and configuration after restart;
- exposes status and configuration through MCP;
- optionally lets the macOS app deliver new summaries automatically.

## Requirements

- Python 3.11+
- `uv` (recommended) or a standard Python virtual environment

## Configure

```bash
cd MCPServer
cp .env.example .env
```

The defaults work without editing `.env`. Runtime data is written to:

```text
MCPServer/data/tech_radar.sqlite3
```

Both `.env` and `data/` are ignored by Git.

Environment values initialize a new database. Later changes made through `configure_tech_radar` are stored in SQLite and are not overwritten on restart.

## Install and run with uv

```bash
brew install uv
cd MCPServer
uv sync --extra dev
uv run aiadvent-tech-radar-mcp
```

The MCP endpoint is:

```text
http://127.0.0.1:8000/mcp
```

Keep one server process running. Multiple Uvicorn workers would create duplicate schedulers and are not supported with the SQLite deployment.

## Install and run without uv

```bash
cd MCPServer
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[dev]'
aiadvent-tech-radar-mcp
```

## MCP tools

### `configure_tech_radar`

Persists topics and collection/digest timing, then reschedules jobs without restarting the server.

Example arguments:

```json
{
  "topics": ["swift", "swiftui", "mcp", "ai agent"],
  "collection_interval_minutes": 15,
  "digest_interval_hours": 6,
  "digest_window_hours": 24,
  "enabled": true
}
```

### `get_tech_digest`

Returns an aggregate from previously collected SQLite snapshots. It does not silently replace the background schedule with an external API call.

```json
{
  "window_hours": 24,
  "limit": 10,
  "prefer_cached": true
}
```

Possible states are `ready`, `warming_up`, `empty`, `stale`, and `unavailable`. Momentum requires at least two snapshots.

### `get_tech_radar_status`

Returns configuration, next run times, the last collection result, record counts, database path, and freshness.

### `run_tech_collection_now`

Runs one immediate refresh for setup and demonstration. Disable this development tool with:

```env
ENABLE_MANUAL_COLLECTION_TOOL=false
```

## Test

```bash
uv run --extra dev pytest
```

For a manual protocol check:

```bash
npx -y @modelcontextprotocol/inspector
```

Choose `Streamable HTTP`, connect to `http://127.0.0.1:8000/mcp`, then call:

1. `get_tech_radar_status`;
2. `run_tech_collection_now`;
3. `get_tech_digest`.

The first digest may be `warming_up`; run another manual collection or wait for the next scheduled snapshot to obtain momentum values.

## Use from AIAdvent

1. Keep `uv run aiadvent-tech-radar-mcp` running.
2. Run the `AIAdventMac` scheme in Xcode.
3. Enter the OpenAI API key.
4. Keep `Use custom MCP server` enabled.
5. Ask, for example:

   ```text
   Покажи главные темы и самые быстрорастущие обсуждения за последние 24 часа.
   ```

The macOS sidebar also has `Automatic Tech Radar summaries`. When enabled, the app checks every 15 minutes, avoids duplicate delivery using a content-based `digest_id`, adds a generated summary to chat, and posts a local notification. If relevant stories, scores, and comment counts have not changed, OpenAI is not called again. Automatic delivery requires the app, MCP server, and Mac to remain running.

## 24/7 limitation

The scheduler lives for the lifetime of the Python process. A sleeping or powered-off Mac cannot collect data. For true 24/7 operation, run exactly one server instance on an always-on machine or a host with a persistent volume for `tech_radar.sqlite3`.
