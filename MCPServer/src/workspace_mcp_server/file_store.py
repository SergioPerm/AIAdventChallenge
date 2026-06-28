from __future__ import annotations

import hashlib
import re
from pathlib import Path

from .models import ReadFileResponse, SavedFileResponse, VerifiedFileResponse


class UnsafeFilenameError(ValueError):
    """Raised when a requested filename could escape the output directory."""


class FileTooLargeError(ValueError):
    """Raised when an existing file is too large to return through MCP."""


class MarkdownFileStore:
    def __init__(self, output_directory: Path, *, maximum_read_bytes: int = 50_000) -> None:
        self.output_directory = output_directory.expanduser().resolve()
        self.maximum_read_bytes = maximum_read_bytes

    def save(self, content: str, filename: str | None = None) -> SavedFileResponse:
        requested_name = "research-note.md" if filename is None else filename
        safe_name = self._safe_new_filename(requested_name)
        self.output_directory.mkdir(parents=True, exist_ok=True)
        destination = self._available_destination(safe_name)
        encoded = content.encode("utf-8")

        with destination.open("xb") as output_file:
            output_file.write(encoded)

        return SavedFileResponse(
            filename=destination.name,
            path=str(destination),
            bytes_written=len(encoded),
            sha256=hashlib.sha256(encoded).hexdigest(),
        )

    def read(self, filename: str) -> ReadFileResponse:
        destination = self._existing_destination(filename)
        encoded = destination.read_bytes()
        if len(encoded) > self.maximum_read_bytes:
            raise FileTooLargeError(
                f"file exceeds the maximum readable size of {self.maximum_read_bytes} bytes"
            )

        return ReadFileResponse(
            filename=destination.name,
            path=str(destination),
            content=encoded.decode("utf-8"),
            bytes_read=len(encoded),
            sha256=hashlib.sha256(encoded).hexdigest(),
        )

    def verify(self, filename: str) -> VerifiedFileResponse:
        destination = self._safe_existing_destination(filename)
        if not destination.is_file():
            return VerifiedFileResponse(
                filename=destination.name,
                path=str(destination),
                exists=False,
            )

        encoded = destination.read_bytes()
        return VerifiedFileResponse(
            filename=destination.name,
            path=str(destination),
            exists=True,
            bytes=len(encoded),
            sha256=hashlib.sha256(encoded).hexdigest(),
        )

    def _safe_new_filename(self, filename: str) -> str:
        requested = filename.strip()
        self._validate_single_relative_name(requested)

        path = Path(requested)
        stem = path.stem if path.suffix.casefold() == ".md" else requested
        normalized = "-".join(
            part for part in re.split(r"[^\w]+", stem, flags=re.UNICODE) if part
        ).strip("-_")
        if not normalized:
            normalized = "research-note"
        return f"{normalized[:80]}.md"

    def _safe_existing_destination(self, filename: str) -> Path:
        requested = filename.strip()
        self._validate_single_relative_name(requested)
        destination = (self.output_directory / requested).resolve()
        if destination.parent != self.output_directory:
            raise UnsafeFilenameError("filename resolves outside the output directory")
        return destination

    def _existing_destination(self, filename: str) -> Path:
        destination = self._safe_existing_destination(filename)
        if not destination.is_file():
            raise FileNotFoundError(f"workspace file does not exist: {destination.name}")
        return destination

    @staticmethod
    def _validate_single_relative_name(filename: str) -> None:
        path = Path(filename)
        if not filename or path.is_absolute() or len(path.parts) != 1:
            raise UnsafeFilenameError(
                "filename must be a single relative filename without directories"
            )

    def _available_destination(self, filename: str) -> Path:
        stem = Path(filename).stem
        destination = (self.output_directory / filename).resolve()
        if destination.parent != self.output_directory:
            raise UnsafeFilenameError("filename resolves outside the output directory")

        suffix = 2
        while destination.exists():
            destination = self.output_directory / f"{stem}-{suffix}.md"
            suffix += 1
        return destination
