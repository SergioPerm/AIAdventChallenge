from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from typing import Protocol

from .models import Chunk, Document, PageSpan, StrategyName


WORD_RE = re.compile(r"\S+")
MARKDOWN_HEADING_RE = re.compile(r"^(#{1,6})\s+(.+?)\s*$")
SWIFT_DECLARATION_RE = re.compile(
    r"^\s*(?:(?:public|private|fileprivate|internal|open|final|static|class|mutating|nonmutating|override|convenience|required|actor|indirect)\s+)*"
    r"(?:class|struct|enum|actor|protocol|extension|func|init|deinit|typealias)\b.*"
)
PYTHON_DECLARATION_RE = re.compile(r"^\s*(?:async\s+def|def|class)\s+[A-Za-z_]\w*")
TOML_SECTION_RE = re.compile(r"^\s*\[\[?([^\]]+)\]\]?\s*$")


class ChunkingStrategy(Protocol):
    name: StrategyName

    def chunk(self, document: Document) -> list[Chunk]: ...


@dataclass(slots=True, frozen=True)
class Section:
    name: str
    start: int
    end: int
    page_number: int | None = None


def _stable_chunk_id(
    document: Document,
    strategy: StrategyName,
    section: str,
    start: int,
    end: int,
    text: str,
) -> str:
    text_hash = hashlib.sha256(text.encode("utf-8")).hexdigest()
    raw = "|".join(
        [document.document_id, strategy, section, str(start), str(end), text_hash]
    )
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:20]


def _page_for_offset(page_spans: tuple[PageSpan, ...], offset: int) -> int | None:
    for span in page_spans:
        if span.start_offset <= offset < span.end_offset:
            return span.page_number
    return page_spans[-1].page_number if page_spans else None


def _make_chunk(
    *,
    document: Document,
    strategy: StrategyName,
    section: str,
    chunk_index: int,
    start: int,
    end: int,
    page_number: int | None = None,
) -> Chunk:
    text = document.text[start:end].strip()
    leading = len(document.text[start:end]) - len(document.text[start:end].lstrip())
    trailing = len(document.text[start:end]) - len(document.text[start:end].rstrip())
    actual_start = start + leading
    actual_end = max(actual_start, end - trailing)
    metadata = {
        "source": document.source,
        "file": document.file_name,
        "title": document.title,
        "section": section,
        "chunk_id": "",
        "strategy": strategy,
        "document_type": document.document_type,
        "chunk_index": chunk_index,
        "start_offset": actual_start,
        "end_offset": actual_end,
        "content_sha256": document.content_sha256,
    }
    resolved_page = page_number or _page_for_offset(document.page_spans, actual_start)
    if resolved_page is not None:
        metadata["page_number"] = resolved_page
    chunk_id = _stable_chunk_id(
        document, strategy, section, actual_start, actual_end, text
    )
    metadata["chunk_id"] = chunk_id
    return Chunk(
        chunk_id=chunk_id,
        document_id=document.document_id,
        strategy=strategy,
        source=document.source,
        file_name=document.file_name,
        title=document.title,
        section=section or document.title,
        document_type=document.document_type,
        chunk_index=chunk_index,
        start_offset=actual_start,
        end_offset=actual_end,
        page_number=resolved_page,
        word_count=len(WORD_RE.findall(text)),
        char_count=len(text),
        text=text,
        metadata=metadata,
    )


def _window_chunks(
    *,
    document: Document,
    strategy: StrategyName,
    section: str,
    range_start: int,
    range_end: int,
    size_words: int,
    overlap_words: int,
    first_index: int,
    page_number: int | None = None,
) -> list[Chunk]:
    segment = document.text[range_start:range_end]
    words = list(WORD_RE.finditer(segment))
    if not words:
        return []
    chunks: list[Chunk] = []
    step = size_words - overlap_words
    word_start = 0
    while word_start < len(words):
        word_end = min(word_start + size_words, len(words))
        start = range_start + words[word_start].start()
        end = range_start + words[word_end - 1].end()
        chunks.append(
            _make_chunk(
                document=document,
                strategy=strategy,
                section=section,
                chunk_index=first_index + len(chunks),
                start=start,
                end=end,
                page_number=page_number,
            )
        )
        if word_end >= len(words):
            break
        word_start += step
    return chunks


class FixedSizeChunker:
    name: StrategyName = "fixed"

    def __init__(self, size_words: int = 220, overlap_words: int = 40) -> None:
        if size_words <= overlap_words:
            raise ValueError("size_words must be larger than overlap_words")
        self.size_words = size_words
        self.overlap_words = overlap_words

    def chunk(self, document: Document) -> list[Chunk]:
        chunks = _window_chunks(
            document=document,
            strategy=self.name,
            section=document.title,
            range_start=0,
            range_end=len(document.text),
            size_words=self.size_words,
            overlap_words=self.overlap_words,
            first_index=0,
        )
        sections = _sections(document)
        return [
            _replace_section(chunk, _section_at(sections, chunk.start_offset).name)
            for chunk in chunks
        ]


class StructuralChunker:
    name: StrategyName = "structural"

    def __init__(self, max_words: int = 320, overlap_words: int = 30) -> None:
        if max_words <= overlap_words:
            raise ValueError("max_words must be larger than overlap_words")
        self.max_words = max_words
        self.overlap_words = overlap_words

    def chunk(self, document: Document) -> list[Chunk]:
        result: list[Chunk] = []
        for section in _sections(document):
            word_count = len(WORD_RE.findall(document.text[section.start : section.end]))
            if word_count <= self.max_words:
                chunk = _make_chunk(
                    document=document,
                    strategy=self.name,
                    section=section.name,
                    chunk_index=len(result),
                    start=section.start,
                    end=section.end,
                    page_number=section.page_number,
                )
                if chunk.text:
                    result.append(chunk)
            else:
                result.extend(
                    _window_chunks(
                        document=document,
                        strategy=self.name,
                        section=section.name,
                        range_start=section.start,
                        range_end=section.end,
                        size_words=self.max_words,
                        overlap_words=self.overlap_words,
                        first_index=len(result),
                        page_number=section.page_number,
                    )
                )
        return result


def _replace_section(chunk: Chunk, section: str) -> Chunk:
    metadata = dict(chunk.metadata)
    metadata["section"] = section
    chunk_id = _stable_chunk_id(
        Document(
            document_id=chunk.document_id,
            source=chunk.source,
            file_name=chunk.file_name,
            title=chunk.title,
            document_type=chunk.document_type,
            text=chunk.text,
            content_sha256=str(chunk.metadata["content_sha256"]),
            size_bytes=0,
            word_count=chunk.word_count,
        ),
        chunk.strategy,
        section,
        chunk.start_offset,
        chunk.end_offset,
        chunk.text,
    )
    metadata["chunk_id"] = chunk_id
    return Chunk(
        chunk_id=chunk_id,
        document_id=chunk.document_id,
        strategy=chunk.strategy,
        source=chunk.source,
        file_name=chunk.file_name,
        title=chunk.title,
        section=section,
        document_type=chunk.document_type,
        chunk_index=chunk.chunk_index,
        start_offset=chunk.start_offset,
        end_offset=chunk.end_offset,
        page_number=chunk.page_number,
        word_count=chunk.word_count,
        char_count=chunk.char_count,
        text=chunk.text,
        metadata=metadata,
    )


def _section_at(sections: list[Section], offset: int) -> Section:
    previous = sections[0]
    for section in sections:
        if section.start > offset:
            break
        previous = section
    return previous


def _sections(document: Document) -> list[Section]:
    if document.document_type == "pdf" and document.page_spans:
        return [
            Section(f"Page {span.page_number}", span.start_offset, span.end_offset, span.page_number)
            for span in document.page_spans
        ]
    if document.document_type == "md":
        return _markdown_sections(document)
    if document.document_type == "swift":
        return _declaration_sections(document, SWIFT_DECLARATION_RE)
    if document.document_type == "py":
        return _declaration_sections(document, PYTHON_DECLARATION_RE)
    if document.document_type == "toml":
        return _toml_sections(document)
    return _paragraph_sections(document)


def _line_offsets(text: str) -> list[tuple[int, str]]:
    result: list[tuple[int, str]] = []
    offset = 0
    for line in text.splitlines(keepends=True):
        result.append((offset, line.rstrip("\r\n")))
        offset += len(line)
    if not result:
        result.append((0, text))
    return result


def _boundaries_to_sections(
    document: Document, boundaries: list[tuple[int, str, int | None]]
) -> list[Section]:
    if not boundaries or boundaries[0][0] > 0:
        boundaries.insert(0, (0, document.title, None))
    sections: list[Section] = []
    for index, (start, name, page) in enumerate(boundaries):
        end = boundaries[index + 1][0] if index + 1 < len(boundaries) else len(document.text)
        if document.text[start:end].strip():
            sections.append(Section(name=name or document.title, start=start, end=end, page_number=page))
    return sections or [Section(document.title, 0, len(document.text))]


def _markdown_sections(document: Document) -> list[Section]:
    boundaries: list[tuple[int, str, int | None]] = []
    stack: list[str] = []
    inside_fence = False
    for offset, line in _line_offsets(document.text):
        if line.strip().startswith("```") or line.strip().startswith("~~~"):
            inside_fence = not inside_fence
            continue
        if inside_fence:
            continue
        match = MARKDOWN_HEADING_RE.match(line)
        if not match:
            continue
        level = len(match.group(1))
        title = match.group(2).strip()
        stack = stack[: level - 1] + [title]
        boundaries.append((offset, " / ".join(stack), None))
    return _boundaries_to_sections(document, boundaries)


def _declaration_sections(document: Document, pattern: re.Pattern[str]) -> list[Section]:
    boundaries: list[tuple[int, str, int | None]] = []
    for offset, line in _line_offsets(document.text):
        if pattern.match(line):
            boundaries.append((offset, line.strip()[:180], None))
    return _boundaries_to_sections(document, boundaries)


def _toml_sections(document: Document) -> list[Section]:
    boundaries: list[tuple[int, str, int | None]] = []
    for offset, line in _line_offsets(document.text):
        match = TOML_SECTION_RE.match(line)
        if match:
            boundaries.append((offset, match.group(1).strip(), None))
    return _boundaries_to_sections(document, boundaries)


def _paragraph_sections(document: Document) -> list[Section]:
    boundaries: list[tuple[int, str, int | None]] = [(0, document.title, None)]
    for match in re.finditer(r"\n\s*\n+", document.text):
        start = match.end()
        if start < len(document.text):
            boundaries.append((start, document.title, None))
    return _boundaries_to_sections(document, boundaries)
