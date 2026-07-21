from __future__ import annotations

import plistlib
import subprocess
from pathlib import Path

import pytest

from release_prep_mcp_server.release_prep import ReleasePrepService, UnsafeReleaseReportError


def _git(root: Path, *arguments: str) -> None:
    subprocess.run(["git", "-C", str(root), *arguments], check=True, capture_output=True, text=True)


def _project(root: Path) -> Path:
    (root / "AIAdvent" / "App").mkdir(parents=True)
    (root / "MCPServer").mkdir()
    (root / "README.md").write_text("# Demo release\n", encoding="utf-8")
    (root / "DAY_34_PROJECT_FILE_ASSISTANT.md").write_text("# Day 34\n", encoding="utf-8")
    (root / "AIAdvent" / "App" / "Agent.swift").write_text("final class Agent {}\n", encoding="utf-8")
    (root / "AIAdvent" / "App" / "AIAdventModel.swift").write_text("enum Demo {}\n", encoding="utf-8")
    (root / "AIAdvent" / "App" / "AIAdventRequestViewModel.swift").write_text("final class ViewModel {}\n", encoding="utf-8")
    (root / "AIAdvent" / "Mac").mkdir()
    (root / "AIAdvent" / "Mac" / "AIAdventMacApp.swift").write_text("@main struct DemoApp {}\n", encoding="utf-8")
    (root / "AIAdvent" / "Mac" / "AIAdventDesktopView.swift").write_text("struct DemoView {}\n", encoding="utf-8")
    with (root / "AIAdvent" / "Info.plist").open("wb") as file:
        plistlib.dump(
            {
                "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
            },
            file,
        )
    (root / "AIAdvent.xcodeproj").mkdir()
    (root / "AIAdvent.xcodeproj" / "project.pbxproj").write_text(
        "MARKETING_VERSION = 1.2.3;\nCURRENT_PROJECT_VERSION = 42;\n",
        encoding="utf-8",
    )
    _git(root, "init")
    _git(root, "config", "user.email", "test@example.com")
    _git(root, "config", "user.name", "Test User")
    _git(root, "add", ".")
    _git(root, "commit", "-m", "Initial release state")
    (root / "README.md").write_text("# Demo release\n\nChanged for release.\n", encoding="utf-8")
    return root


def test_collects_real_git_context_and_app_version(tmp_path: Path) -> None:
    root = _project(tmp_path)

    context = ReleasePrepService(root).collect_release_context()

    assert context.version == "1.2.3"
    assert context.build == "42"
    assert context.head
    assert "README.md" in context.changed_files
    assert "Changed for release" in context.diff_excerpt
    assert context.recent_commits[0].subject == "Initial release state"
    assert {document.path for document in context.documents} == {"README.md", "DAY_34_PROJECT_FILE_ASSISTANT.md"}


def test_runs_only_fixed_release_checks_and_reports_failure(tmp_path: Path) -> None:
    root = _project(tmp_path)
    observed_commands: list[list[str]] = []

    def runner(command: list[str], cwd: Path, timeout: int) -> subprocess.CompletedProcess[str]:
        observed_commands.append(command)
        returncode = 1 if "pytest" in command else 0
        output = "test failure" if returncode else "ok"
        return subprocess.CompletedProcess(command, returncode, stdout=output, stderr="")

    checks = ReleasePrepService(root, command_runner=runner).run_release_checks()

    assert checks.ready_for_manual_release is False
    assert [check.name for check in checks.checks] == ["git_diff_check", "mcp_python_tests", "swift_syntax"]
    assert checks.checks[1].status == "failed"
    assert all(command[0] in {"git", "swiftc"} or "pytest" in command for command in observed_commands)


def test_writes_versioned_report_with_deterministic_diff(tmp_path: Path) -> None:
    root = _project(tmp_path)
    service = ReleasePrepService(root)

    first = service.write_release_report("1.2.3", "# Release readiness\n\nReady for review.\n")
    second = service.write_release_report("1.2.3", "# Release readiness\n\nNeeds signing review.\n")

    assert first.path == "docs/generated/release-readiness-1.2.3.md"
    assert first.created is True
    assert second.created is False
    assert "-Ready for review." in second.diff
    assert "+Needs signing review." in second.diff
    with pytest.raises(UnsafeReleaseReportError):
        service.write_release_report("../unsafe", "# No")
