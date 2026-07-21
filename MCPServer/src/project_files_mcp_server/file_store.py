from __future__ import annotations

import difflib
import hashlib
import os
from pathlib import Path

from .models import (
    GeneratedMarkdownWriteResponse,
    ProjectFileListResponse,
    ProjectFileReadResponse,
    ProjectTextMatch,
    ProjectTextSearchResponse,
)


class UnsafeProjectPathError(ValueError):
    """Raised when a path is outside the approved Day 34 project scope."""


class ProjectFileStore:
    _text_extensions = {
        ".json",
        ".md",
        ".plist",
        ".py",
        ".swift",
        ".toml",
        ".txt",
        ".xcconfig",
        ".yaml",
        ".yml",
    }
    _blocked_directory_names = {
        ".build",
        ".git",
        ".pytest_cache",
        ".venv",
        "DerivedData",
        "__pycache__",
        "build",
        "node_modules",
        "output",
    }
    _maximum_file_bytes = 120_000
    _maximum_read_bytes = 50_000
    _maximum_diff_characters = 12_000

    def __init__(self, root: Path) -> None:
        self.root = root.expanduser().resolve()

    def list_files(self, path_prefix: str | None, *, limit: int) -> ProjectFileListResponse:
        directory = self._resolve_directory(path_prefix)
        files = [self._relative_path(path) for path in self._iter_text_files(directory)]
        files.sort()
        return ProjectFileListResponse(
            root=str(self.root),
            files=files[:limit],
            truncated=len(files) > limit,
        )

    def search_text(
        self, query: str, path_prefix: str | None, *, limit: int
    ) -> ProjectTextSearchResponse:
        normalized_query = " ".join(query.split())
        if not normalized_query:
            raise ValueError("query cannot contain only whitespace")
        directory = self._resolve_directory(path_prefix)
        needle = normalized_query.casefold()
        searched_files = 0
        matches: list[ProjectTextMatch] = []
        truncated = False
        for path in self._iter_text_files(directory):
            searched_files += 1
            for line_number, line in enumerate(self._read_text(path).splitlines(), start=1):
                if needle not in line.casefold():
                    continue
                matches.append(
                    ProjectTextMatch(
                        path=self._relative_path(path),
                        line=line_number,
                        text=line.strip()[:500],
                    )
                )
                if len(matches) >= limit:
                    truncated = True
                    break
            if truncated:
                break
        return ProjectTextSearchResponse(
            query=normalized_query,
            searched_files=searched_files,
            matches=matches,
            truncated=truncated,
        )

    def read_file(self, path: str) -> ProjectFileReadResponse:
        destination = self._resolve_existing_file(path)
        encoded = destination.read_bytes()
        if len(encoded) > self._maximum_read_bytes:
            raise ValueError(
                f"file exceeds the maximum readable size of {self._maximum_read_bytes} bytes"
            )
        return ProjectFileReadResponse(
            path=self._relative_path(destination),
            content=encoded.decode("utf-8"),
            bytes_read=len(encoded),
        )

    def write_generated_markdown(self, path: str, content: str) -> GeneratedMarkdownWriteResponse:
        destination = self._resolve_generated_markdown(path)
        destination.parent.mkdir(parents=True, exist_ok=True)
        previous = destination.read_text(encoding="utf-8") if destination.exists() else ""
        created = not destination.exists()
        encoded = content.encode("utf-8")
        destination.write_bytes(encoded)
        diff = "".join(
            difflib.unified_diff(
                previous.splitlines(keepends=True),
                content.splitlines(keepends=True),
                fromfile=f"a/{self._relative_path(destination)}",
                tofile=f"b/{self._relative_path(destination)}",
            )
        )
        diff_truncated = len(diff) > self._maximum_diff_characters
        if diff_truncated:
            diff = diff[: self._maximum_diff_characters] + "\n[diff truncated]\n"
        return GeneratedMarkdownWriteResponse(
            path=self._relative_path(destination),
            created=created,
            bytes_written=len(encoded),
            sha256=hashlib.sha256(encoded).hexdigest(),
            diff=diff,
            diff_truncated=diff_truncated,
        )

    def _iter_text_files(self, directory: Path):
        if not directory.is_dir():
            return
        for path in directory.rglob("*"):
            if not path.is_file() or not self._is_allowed_source(path):
                continue
            try:
                if path.stat().st_size <= self._maximum_file_bytes:
                    yield path
            except OSError:
                continue

    def _resolve_directory(self, path_prefix: str | None) -> Path:
        if path_prefix is None or not path_prefix.strip():
            return self.root
        destination = self._resolve_project_path(path_prefix)
        if not destination.is_dir():
            raise ValueError(f"project directory does not exist: {path_prefix}")
        return destination

    def _resolve_existing_file(self, path: str) -> Path:
        destination = self._resolve_project_path(path)
        if not destination.is_file() or not self._is_allowed_source(destination):
            raise UnsafeProjectPathError("path is not an approved readable project text file")
        return destination

    def _resolve_generated_markdown(self, path: str) -> Path:
        destination = self._resolve_project_path(path)
        relative = destination.relative_to(self.root)
        if relative.parts[:2] != ("docs", "generated") or destination.suffix.casefold() != ".md":
            raise UnsafeProjectPathError("writes are allowed only to docs/generated/*.md")
        return destination

    def _resolve_project_path(self, requested: str) -> Path:
        normalized = requested.strip().replace("\\", "/")
        path = Path(normalized)
        if not normalized or path.is_absolute() or ".." in path.parts:
            raise UnsafeProjectPathError("path must be a non-empty project-relative path")
        destination = (self.root / path).resolve()
        if not destination.is_relative_to(self.root):
            raise UnsafeProjectPathError("path resolves outside the configured project root")
        if any(part in self._blocked_directory_names for part in destination.relative_to(self.root).parts):
            raise UnsafeProjectPathError("path is in a blocked project directory")
        return destination

    def _is_allowed_source(self, path: Path) -> bool:
        try:
            relative = path.resolve().relative_to(self.root)
        except ValueError:
            return False
        if any(part in self._blocked_directory_names for part in relative.parts):
            return False
        if path.name.startswith(".env") or path.suffix.casefold() in {".key", ".pem"}:
            return False
        return path.suffix.casefold() in self._text_extensions

    def _read_text(self, path: Path) -> str:
        return path.read_text(encoding="utf-8", errors="replace")

    def _relative_path(self, path: Path) -> str:
        return str(path.relative_to(self.root)).replace(os.sep, "/")
