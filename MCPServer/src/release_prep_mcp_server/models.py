from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class ReleaseCommit(StrictModel):
    short_hash: str
    subject: str


class ReleaseDocument(StrictModel):
    path: str
    excerpt: str
    truncated: bool = False


class ReleaseContextResponse(StrictModel):
    root: str
    branch: str
    head: str
    version: str
    build: str | None = None
    working_tree: list[str] = Field(default_factory=list)
    changed_files: list[str] = Field(default_factory=list)
    diff_stat: str
    diff_excerpt: str
    diff_truncated: bool = False
    recent_commits: list[ReleaseCommit] = Field(default_factory=list)
    documents: list[ReleaseDocument] = Field(default_factory=list)


class ReleaseCheckResult(StrictModel):
    name: str
    status: str
    command: str
    details: str
    duration_milliseconds: int = Field(ge=0)


class ReleaseChecksResponse(StrictModel):
    root: str
    ready_for_manual_release: bool
    checks: list[ReleaseCheckResult] = Field(default_factory=list)


class ReleaseReportWriteResponse(StrictModel):
    path: str
    created: bool
    bytes_written: int = Field(ge=0)
    sha256: str
    diff: str
    diff_truncated: bool = False
