from __future__ import annotations

import hashlib

from indexing_mcp_server.chunkers import FixedSizeChunker, StructuralChunker
from indexing_mcp_server.models import Document


def document(source: str, document_type: str, text: str) -> Document:
    return Document(
        document_id=hashlib.sha256(source.encode()).hexdigest()[:20],
        source=source,
        file_name=source.split("/")[-1],
        title="Sample",
        document_type=document_type,
        text=text,
        content_sha256=hashlib.sha256(text.encode()).hexdigest(),
        size_bytes=len(text.encode()),
        word_count=len(text.split()),
    )


def test_fixed_chunks_have_overlap_metadata_and_stable_ids() -> None:
    item = document("README.md", "md", "# Intro\n\n" + " ".join(f"word{index}" for index in range(30)))
    chunker = FixedSizeChunker(size_words=10, overlap_words=3)

    first = chunker.chunk(item)
    second = chunker.chunk(item)

    assert len(first) >= 4
    assert [chunk.chunk_id for chunk in first] == [chunk.chunk_id for chunk in second]
    assert all(chunk.word_count <= 10 for chunk in first)
    assert first[0].text.split()[-3:] == first[1].text.split()[:3]
    assert all(chunk.metadata["source"] == "README.md" for chunk in first)
    assert all(chunk.metadata["chunk_id"] == chunk.chunk_id for chunk in first)


def test_structural_markdown_preserves_heading_sections_and_splits_oversized() -> None:
    text = "# Root\nintro\n\n## Setup\n" + " ".join(["setup"] * 18) + "\n\n## Usage\nshort"
    chunks = StructuralChunker(max_words=10, overlap_words=2).chunk(
        document("guide.md", "md", text)
    )

    sections = {chunk.section for chunk in chunks}
    assert "Root / Setup" in sections
    assert "Root / Usage" in sections
    assert sum(chunk.section == "Root / Setup" for chunk in chunks) >= 2
    assert any(chunk.text.startswith("## Setup") for chunk in chunks)


def test_structural_code_uses_swift_and_python_declarations() -> None:
    swift_chunks = StructuralChunker(max_words=50, overlap_words=5).chunk(
        document("Agent.swift", "swift", "struct Agent {\n}\n\nfunc execute() {\n}\n")
    )
    python_chunks = StructuralChunker(max_words=50, overlap_words=5).chunk(
        document("server.py", "py", "class Server:\n    pass\n\nasync def run():\n    pass\n")
    )

    assert any("struct Agent" in chunk.section for chunk in swift_chunks)
    assert any("func execute" in chunk.section for chunk in swift_chunks)
    assert any("class Server" in chunk.section for chunk in python_chunks)
    assert any("async def run" in chunk.section for chunk in python_chunks)

