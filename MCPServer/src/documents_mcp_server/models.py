from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SummarySource(StrictModel):
    title: str
    url: str


class SummaryResponse(StrictModel):
    title: str
    overview: str
    key_points: list[str]
    sources: list[SummarySource]
    markdown: str


class ComparisonItem(StrictModel):
    title: str
    overview: str
    key_points: list[str]
    sources: list[SummarySource]


class ComparisonResponse(StrictModel):
    title: str
    item_count: int = Field(ge=2)
    items: list[ComparisonItem]
    sources: list[SummarySource]


class ReportResponse(StrictModel):
    title: str
    markdown: str
    sources: list[SummarySource]
