from __future__ import annotations

import json
from pathlib import Path


def test_rag_control_set_has_ten_complete_questions_and_existing_sources() -> None:
    project_root = Path(__file__).resolve().parents[2]
    path = project_root / "MCPServer" / "evaluation" / "rag-control-questions.json"
    questions = json.loads(path.read_text(encoding="utf-8"))

    assert len(questions) == 10
    assert len({item["id"] for item in questions}) == 10
    for item in questions:
        assert item["question"].strip()
        assert item["expectation"].strip()
        assert item["expected_sources"]
        assert all((project_root / source).is_file() for source in item["expected_sources"])
