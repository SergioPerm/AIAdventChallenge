from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Annotated

from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .models import SupportTicketContextResponse, SupportTicketListResponse, SupportTicketSummary


def _data_directory() -> Path:
    configured = os.getenv("SUPPORT_CRM_DATA_DIR")
    if configured:
        return Path(configured).expanduser().resolve()
    return Path(__file__).resolve().parents[2] / "data" / "support"


def _load_records(filename: str) -> list[dict[str, object]]:
    path = _data_directory() / filename
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as error:
        raise RuntimeError(f"Support CRM data file is missing: {path}") from error
    except json.JSONDecodeError as error:
        raise RuntimeError(f"Support CRM data file is invalid JSON: {path}") from error
    if not isinstance(payload, list) or not all(isinstance(item, dict) for item in payload):
        raise RuntimeError(f"Support CRM data file must contain a JSON array: {path}")
    return payload


def _find_ticket(ticket_id: str) -> dict[str, object]:
    normalized_id = ticket_id.strip().upper()
    if not normalized_id:
        raise ValueError("ticket_id cannot be blank")
    for ticket in _load_records("tickets.json"):
        if str(ticket.get("id", "")).upper() == normalized_id:
            return ticket
    raise ValueError(f"Support ticket '{normalized_id}' was not found")


def _find_user(user_id: str) -> dict[str, object]:
    for user in _load_records("users.json"):
        if str(user.get("id", "")) == user_id:
            return user
    raise RuntimeError(f"Support ticket refers to an unknown user '{user_id}'")


mcp = FastMCP(
    "AIAdvent Support CRM MCP",
    instructions=(
        "Expose read-only, synthetic AIAdvent support tickets. Use ticket context only as "
        "confirmed operational data; product instructions must come from the support knowledge base."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("SUPPORT_MCP_PORT", "8005")),
    stateless_http=True,
    json_response=True,
)


@mcp.tool(
    name="get_ticket_context",
    description=(
        "Return a privacy-minimized, read-only context for one AIAdvent support ticket. "
        "Use it before answering a support question about that ticket."
    ),
)
def get_ticket_context(
    ticket_id: Annotated[str, Field(min_length=1, max_length=64, description="Support ticket ID, for example SUP-1003")],
) -> SupportTicketContextResponse:
    ticket = _find_ticket(ticket_id)
    user = _find_user(str(ticket["user_id"]))
    facts = ticket.get("confirmed_facts", [])
    if not isinstance(facts, list) or not all(isinstance(item, str) for item in facts):
        raise RuntimeError("Support ticket confirmed_facts must be an array of strings")
    return SupportTicketContextResponse(
        ticket_id=str(ticket["id"]),
        subject=str(ticket["subject"]),
        status=str(ticket["status"]),
        product_area=str(ticket["product_area"]),
        app_version=str(ticket["app_version"]),
        environment=str(ticket["environment"]),
        description=str(ticket["description"]),
        confirmed_facts=facts,
        user_context=str(user.get("support_context", "No additional support context is available.")),
    )


@mcp.tool(
    name="list_user_tickets",
    description="List read-only ticket summaries for one synthetic AIAdvent support user.",
)
def list_user_tickets(
    user_id: Annotated[str, Field(min_length=1, max_length=64, description="Synthetic support user ID")],
) -> SupportTicketListResponse:
    user = _find_user(user_id.strip())
    tickets = [
        SupportTicketSummary(
            ticket_id=str(ticket["id"]),
            subject=str(ticket["subject"]),
            status=str(ticket["status"]),
        )
        for ticket in _load_records("tickets.json")
        if str(ticket.get("user_id", "")) == str(user["id"])
    ]
    return SupportTicketListResponse(user_id=str(user["id"]), tickets=tickets)


application = mcp.streamable_http_app()


def main() -> None:
    import uvicorn

    uvicorn.run(
        application,
        host=mcp.settings.host,
        port=mcp.settings.port,
        log_level=mcp.settings.log_level.lower(),
    )


if __name__ == "__main__":
    main()
