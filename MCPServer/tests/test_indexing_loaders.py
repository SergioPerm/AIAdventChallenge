from __future__ import annotations

from pathlib import Path

from pypdf import PdfWriter

from indexing_mcp_server.loaders import DocumentLoader


def test_loader_reads_supported_files_and_excludes_generated_directories(tmp_path: Path) -> None:
    (tmp_path / "README.md").write_text("# Demo\n\nUseful documentation.", encoding="utf-8")
    (tmp_path / "Service.swift").write_text("struct Service {\n func run() {}\n}", encoding="utf-8")
    (tmp_path / "config.toml").write_text("[project]\nname = 'demo'", encoding="utf-8")
    (tmp_path / ".build").mkdir()
    (tmp_path / ".build" / "generated.py").write_text("print('ignore')", encoding="utf-8")
    (tmp_path / ".pytest_cache").mkdir()
    (tmp_path / ".pytest_cache" / "README.md").write_text("# Cache", encoding="utf-8")
    (tmp_path / "image.png").write_bytes(b"not text")

    corpus = DocumentLoader().load(tmp_path)

    assert [item.source for item in corpus.documents] == ["README.md", "Service.swift", "config.toml"]
    assert corpus.documents[0].title == "Demo"
    assert all(item.content_sha256 for item in corpus.documents)


def test_loader_reports_pdf_without_extractable_text_as_skipped(tmp_path: Path) -> None:
    writer = PdfWriter()
    writer.add_blank_page(width=100, height=100)
    with (tmp_path / "scan.pdf").open("wb") as handle:
        writer.write(handle)
    (tmp_path / "note.txt").write_text("fallback document", encoding="utf-8")

    corpus = DocumentLoader().load(tmp_path)

    assert [item.source for item in corpus.documents] == ["note.txt"]
    assert corpus.skipped[0].source == "scan.pdf"
    assert "extractable text" in corpus.skipped[0].reason
