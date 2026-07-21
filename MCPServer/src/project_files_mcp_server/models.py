from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ProjectFileListResponse(StrictModel):
    root: str
    files: list[str] = Field(default_factory=list)
    truncated: bool = False


class ProjectTextMatch(StrictModel):
    path: str
    line: int = Field(ge=1)
    text: str


class ProjectTextSearchResponse(StrictModel):
    query: str
    searched_files: int = Field(ge=0)
    matches: list[ProjectTextMatch] = Field(default_factory=list)
    truncated: bool = False


class ProjectFileReadResponse(StrictModel):
    path: str
    content: str
    bytes_read: int = Field(ge=0)


class GeneratedMarkdownWriteResponse(StrictModel):
    path: str
    created: bool
    bytes_written: int = Field(ge=0)
    sha256: str
    diff: str
    diff_truncated: bool = False
