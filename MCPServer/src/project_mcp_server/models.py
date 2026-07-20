from __future__ import annotations

from pydantic import BaseModel, ConfigDict


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class GitBranchResponse(StrictModel):
    root: str
    branch: str


class PullRequestReviewContextResponse(StrictModel):
    """Read-only Git data needed by the local PR review command."""

    root: str
    branch: str
    base_ref: str
    changed_files: list[str]
    diff: str
    diff_truncated: bool
