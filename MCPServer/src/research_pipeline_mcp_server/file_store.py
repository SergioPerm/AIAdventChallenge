from __future__ import annotations

import hashlib
import re
from pathlib import Path

from .models import SavedFileResponse


class UnsafeFilenameError(ValueError):
    """Raised when a requested output filename could escape the output directory."""


class MarkdownFileStore:
    def __init__(self, output_directory: Path) -> None:
        self.output_directory = output_directory.expanduser().resolve()

    def save(self, content: str, filename: str | None = None) -> SavedFileResponse:
        requested_name = "research-note.md" if filename is None else filename
        safe_name = self._safe_filename(requested_name)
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

    def _safe_filename(self, filename: str) -> str:
        requested = filename.strip()
        path = Path(requested)
        if not requested or path.is_absolute() or len(path.parts) != 1:
            raise UnsafeFilenameError(
                "filename must be a single relative filename without directories"
            )

        stem = path.stem if path.suffix.casefold() == ".md" else requested
        normalized = "-".join(
            part for part in re.split(r"[^\w]+", stem, flags=re.UNICODE) if part
        ).strip("-_")
        if not normalized:
            normalized = "research-note"
        return f"{normalized[:80]}.md"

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
