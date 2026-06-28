from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class SavedFileResponse(StrictModel):
    filename: str
    path: str
    bytes_written: int = Field(ge=0)
    sha256: str


class ReadFileResponse(StrictModel):
    filename: str
    path: str
    content: str
    bytes_read: int = Field(ge=0)
    sha256: str


class VerifiedFileResponse(StrictModel):
    filename: str
    path: str
    exists: bool
    bytes: int | None = Field(default=None, ge=0)
    sha256: str | None = None
