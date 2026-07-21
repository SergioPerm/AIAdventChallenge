from __future__ import annotations

import json
from pathlib import Path

import pytest

from support_mcp_server.server import get_ticket_context, list_user_tickets


def _write_data(directory: Path) -> None:
    directory.mkdir()
    (directory / "users.json").write_text(
        json.dumps([{"id": "USR-1", "support_context": "Uses the OpenAI provider."}]),
        encoding="utf-8",
    )
    (directory / "tickets.json").write_text(
        json.dumps(
            [
                {
                    "id": "SUP-1",
                    "user_id": "USR-1",
                    "subject": "Authorization fails",
                    "status": "open",
                    "product_area": "OpenAI provider",
                    "app_version": "1.0",
                    "environment": "macOS",
                    "description": "The provider returned 401.",
                    "confirmed_facts": ["The API key field is empty."],
                }
            ]
        ),
        encoding="utf-8",
    )


def test_ticket_context_returns_only_support_safe_fields(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    data = tmp_path / "support"
    _write_data(data)
    monkeypatch.setenv("SUPPORT_CRM_DATA_DIR", str(data))

    context = get_ticket_context("sup-1")

    assert context.ticket_id == "SUP-1"
    assert context.user_context == "Uses the OpenAI provider."
    assert context.confirmed_facts == ["The API key field is empty."]
    assert "user_id" not in context.model_dump()


def test_list_user_tickets_and_unknown_ticket(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    data = tmp_path / "support"
    _write_data(data)
    monkeypatch.setenv("SUPPORT_CRM_DATA_DIR", str(data))

    listed = list_user_tickets("USR-1")
    assert [ticket.ticket_id for ticket in listed.tickets] == ["SUP-1"]

    with pytest.raises(ValueError, match="not found"):
        get_ticket_context("SUP-404")
