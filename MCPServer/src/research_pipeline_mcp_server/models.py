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


class SummarySource(StrictModel):
    title: str
    url: str


class SummaryResponse(StrictModel):
    title: str
    overview: str
    key_points: list[str]
    sources: list[SummarySource]
    markdown: str


class SavedFileResponse(StrictModel):
    filename: str
    path: str
    bytes_written: int = Field(ge=0)
    sha256: str
