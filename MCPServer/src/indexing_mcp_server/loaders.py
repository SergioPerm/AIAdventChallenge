from __future__ import annotations

import hashlib
import os
import re
from pathlib import Path

from pypdf import PdfReader

from .models import Corpus, Document, PageSpan, SkippedDocument


SUPPORTED_EXTENSIONS = {".md", ".txt", ".swift", ".py", ".pdf", ".toml"}
EXCLUDED_DIRECTORY_NAMES = {
    ".git",
    ".build",
    ".idea",
    ".pytest_cache",
    ".swiftpm",
    ".venv",
    "DerivedData",
    "build",
    "__pycache__",
    "Pods",
    "xcuserdata",
    "output",
    "outputs",
}
MARKDOWN_HEADING = re.compile(r"^#\s+(.+?)\s*$", re.MULTILINE)


class DocumentLoader:
    def load(self, corpus_root: Path) -> Corpus:
        root = corpus_root.expanduser().resolve()
        if not root.exists() or not root.is_dir():
            raise ValueError(f"Corpus folder does not exist: {root}")

        documents: list[Document] = []
        skipped: list[SkippedDocument] = []
        for path in self._candidate_paths(root):
            source = path.relative_to(root).as_posix()
            try:
                document = self._load_path(root, path)
            except Exception as error:
                skipped.append(SkippedDocument(source=source, reason=str(error)))
                continue
            if not document.text.strip():
                skipped.append(SkippedDocument(source=source, reason="empty or no extractable text"))
                continue
            documents.append(document)

        documents.sort(key=lambda item: item.source)
        skipped.sort(key=lambda item: item.source)
        if not documents:
            raise ValueError(f"No supported non-empty documents found in {root}")
        return Corpus(root=root, documents=tuple(documents), skipped=tuple(skipped))

    def _candidate_paths(self, root: Path) -> list[Path]:
        candidates: list[Path] = []
        for directory, names, files in os.walk(root, followlinks=False):
            names[:] = [
                name
                for name in names
                if name not in EXCLUDED_DIRECTORY_NAMES
                and not (Path(directory) / name).is_symlink()
            ]
            for file_name in files:
                path = Path(directory) / file_name
                if not path.is_symlink() and path.suffix.lower() in SUPPORTED_EXTENSIONS:
                    candidates.append(path)
        return sorted(candidates)

    def _load_path(self, root: Path, path: Path) -> Document:
        source = path.relative_to(root).as_posix()
        if path.suffix.lower() == ".pdf":
            text, page_spans = self._load_pdf(path)
            document_type = "pdf"
        else:
            text = path.read_text(encoding="utf-8")
            text = self._normalize_text(text)
            page_spans = ()
            document_type = path.suffix.lower().lstrip(".")

        encoded = text.encode("utf-8")
        digest = hashlib.sha256(encoded).hexdigest()
        document_id = hashlib.sha256(source.encode("utf-8")).hexdigest()[:20]
        return Document(
            document_id=document_id,
            source=source,
            file_name=path.name,
            title=self._title(path, text),
            document_type=document_type,
            text=text,
            content_sha256=digest,
            size_bytes=path.stat().st_size,
            word_count=len(re.findall(r"\S+", text)),
            page_count=len(page_spans) if page_spans else None,
            page_spans=page_spans,
        )

    def _load_pdf(self, path: Path) -> tuple[str, tuple[PageSpan, ...]]:
        reader = PdfReader(str(path))
        parts: list[str] = []
        spans: list[PageSpan] = []
        offset = 0
        for index, page in enumerate(reader.pages, start=1):
            page_text = self._normalize_text(page.extract_text() or "").strip()
            if not page_text:
                continue
            if parts:
                parts.append("\n\n")
                offset += 2
            start = offset
            parts.append(page_text)
            offset += len(page_text)
            spans.append(PageSpan(index, start, offset))
        return "".join(parts), tuple(spans)

    def _normalize_text(self, text: str) -> str:
        normalized = text.replace("\r\n", "\n").replace("\r", "\n")
        normalized = re.sub(r"\n{4,}", "\n\n\n", normalized)
        return normalized.strip()

    def _title(self, path: Path, text: str) -> str:
        if path.suffix.lower() == ".md":
            match = MARKDOWN_HEADING.search(text)
            if match:
                return match.group(1).strip()
        return path.stem
