from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SearchResult(StrictModel):
    title: str
    extract: str
    url: str


class SearchResponse(StrictModel):
    query: str
    language: str
    result_count: int = Field(ge=0)
    results: list[SearchResult]
