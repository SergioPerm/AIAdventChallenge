from __future__ import annotations

import hashlib

import pytest

from workspace_mcp_server.file_store import MarkdownFileStore, UnsafeFilenameError


def test_save_writes_markdown_and_reports_integrity(tmp_path) -> None:
    content = "# Note\n\nPipeline result.\n"
    result = MarkdownFileStore(tmp_path).save(content, "My Note")

    destination = tmp_path / "My-Note.md"
    assert destination.read_text() == content
    assert result.filename == "My-Note.md"
    assert result.path == str(destination.resolve())
    assert result.bytes_written == len(content.encode())
    assert result.sha256 == hashlib.sha256(content.encode()).hexdigest()


def test_save_does_not_overwrite_existing_file(tmp_path) -> None:
    store = MarkdownFileStore(tmp_path)

    first = store.save("first", "note.md")
    second = store.save("second", "note.md")

    assert first.filename == "note.md"
    assert second.filename == "note-2.md"
    assert (tmp_path / "note.md").read_text() == "first"
    assert (tmp_path / "note-2.md").read_text() == "second"


@pytest.mark.parametrize("filename", ["../note.md", "/tmp/note.md", "folder/note.md", ""])
def test_save_rejects_unsafe_filename(tmp_path, filename: str) -> None:
    with pytest.raises(UnsafeFilenameError):
        MarkdownFileStore(tmp_path).save("content", filename)


def test_read_returns_content_and_integrity(tmp_path) -> None:
    store = MarkdownFileStore(tmp_path)
    saved = store.save("# Stored\n", "stored.md")

    result = store.read(saved.filename)

    assert result.content == "# Stored\n"
    assert result.bytes_read == saved.bytes_written
    assert result.sha256 == saved.sha256


def test_verify_reports_existing_and_missing_files(tmp_path) -> None:
    store = MarkdownFileStore(tmp_path)
    saved = store.save("content", "note.md")

    existing = store.verify(saved.filename)
    missing = store.verify("missing.md")

    assert existing.exists is True
    assert existing.bytes == saved.bytes_written
    assert existing.sha256 == saved.sha256
    assert missing.exists is False
    assert missing.bytes is None
    assert missing.sha256 is None


@pytest.mark.parametrize("filename", ["../note.md", "/tmp/note.md", "folder/note.md", ""])
def test_read_and_verify_reject_unsafe_filename(tmp_path, filename: str) -> None:
    store = MarkdownFileStore(tmp_path)
    with pytest.raises(UnsafeFilenameError):
        store.read(filename)
    with pytest.raises(UnsafeFilenameError):
        store.verify(filename)
