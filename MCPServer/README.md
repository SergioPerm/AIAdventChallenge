# AIAdvent GitHub MCP Server

Local read-only MCP server built with Python and FastMCP. It exposes current GitHub repository metadata to the AIAdvent macOS agent through Streamable HTTP.

## Requirements

- Python 3.11+
- `uv` (recommended) or a standard Python virtual environment
- a GitHub personal access token with read-only access to the repositories you want to inspect

## Configure

```bash
cd MCPServer
cp .env.example .env
```

Replace `github_pat_replace_me` in `.env` with the real PAT. The `.env` file is ignored by Git.

## Install and run with uv

```bash
brew install uv
cd MCPServer
uv sync --extra dev
uv run aiadvent-github-mcp
```

The application connects to:

```text
http://127.0.0.1:8000/mcp
```

## Install and run without uv

```bash
cd MCPServer
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[dev]'
aiadvent-github-mcp
```

## Test

```bash
uv run --extra dev pytest
```

or, from the activated virtual environment:

```bash
pytest
```

For a manual protocol check, start the server and then run:

```bash
npx -y @modelcontextprotocol/inspector
```

Choose `Streamable HTTP` and connect to `http://127.0.0.1:8000/mcp`.

## Use from AIAdvent

1. Keep `uv run aiadvent-github-mcp` running in Terminal.
2. Run the `AIAdventMac` scheme in Xcode.
3. Enter the OpenAI API key in the app.
4. Ask, for example: `Расскажи об актуальном состоянии репозитория swiftlang/swift.`

The app has no separate MCP test screen. On every agent request it connects to this server, discovers the available tools, lets the model choose a tool, executes the MCP call, and sends the result back to the model to produce the final chat answer.

The previous app version stored a GitHub PAT in macOS Keychain for GitHub Copilot MCP. This server does not read that Keychain entry. If needed, copy the token through Keychain Access into `MCPServer/.env`; do not commit that file.

## Tool

`get_repository_summary(owner, repository)` returns repository name, description, URL, stars, forks, open issue/PR count, primary language, default branch, license, archive status, and last update time.
