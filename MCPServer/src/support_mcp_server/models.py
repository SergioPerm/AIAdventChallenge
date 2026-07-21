from __future__ import annotations

from pydantic import BaseModel, Field


class SupportTicketSummary(BaseModel):
    ticket_id: str
    subject: str
    status: str


class SupportTicketListResponse(BaseModel):
    user_id: str
    tickets: list[SupportTicketSummary] = Field(default_factory=list)


class SupportTicketContextResponse(BaseModel):
    ticket_id: str
    subject: str
    status: str
    product_area: str
    app_version: str
    environment: str
    description: str
    confirmed_facts: list[str]
    user_context: str
