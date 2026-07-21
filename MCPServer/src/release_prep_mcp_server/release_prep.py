from __future__ import annotations

import difflib
import hashlib
import os
import plistlib
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Callable

from .models import (
    ReleaseCheckResult,
    ReleaseChecksResponse,
    ReleaseCommit,
    ReleaseContextResponse,
    ReleaseDocument,
    ReleaseReportWriteResponse,
)


class UnsafeReleaseReportError(ValueError):
    """Raised when an output name is not safe for a generated release report."""


CommandRunner = Callable[[list[str], Path, int], subprocess.CompletedProcess[str]]


class ReleasePrepService:
    _maximum_diff_characters = 16_000
    _maximum_document_characters = 4_000
    _maximum_diff_output_characters = 12_000
    _release_document_paths = (
        "README.md",
        "DAY_32_AI_PR_REVIEW.md",
        "DAY_33_USER_SUPPORT_ASSISTANT.md",
        "DAY_34_PROJECT_FILE_ASSISTANT.md",
    )

    def __init__(self, root: Path, command_runner: CommandRunner | None = None) -> None:
        self.root = root.expanduser().resolve()
        self._command_runner = command_runner or self._run_command

    def collect_release_context(self) -> ReleaseContextResponse:
        self._ensure_root()
        branch = self._git(["branch", "--show-current"]).strip() or "detached HEAD"
        head = self._git(["rev-parse", "--short", "HEAD"]).strip()
        status = [line for line in self._git(["status", "--short"]).splitlines() if line]
        changed_files = [
            path
            for path in self._git(["diff", "--name-only", "HEAD"]).splitlines()
            if path
        ]
        diff_stat = self._git(["diff", "--stat", "HEAD"]).strip() or "No tracked working-tree changes."
        full_diff = self._git(["diff", "--no-ext-diff", "--unified=3", "HEAD"])
        diff_truncated = len(full_diff) > self._maximum_diff_characters
        diff_excerpt = full_diff[: self._maximum_diff_characters]
        if diff_truncated:
            diff_excerpt += "\n\n[diff truncated by Release Prep MCP]"
        commits = self._recent_commits()
        version, build = self._app_version()
        return ReleaseContextResponse(
            root=str(self.root),
            branch=branch,
            head=head,
            version=version,
            build=build,
            working_tree=status,
            changed_files=changed_files,
            diff_stat=diff_stat,
            diff_excerpt=diff_excerpt or "No tracked working-tree diff.",
            diff_truncated=diff_truncated,
            recent_commits=commits,
            documents=self._release_documents(),
        )

    def run_release_checks(self) -> ReleaseChecksResponse:
        self._ensure_root()
        checks = [self._git_diff_check(), self._python_tests(), self._swift_syntax_check()]
        return ReleaseChecksResponse(
            root=str(self.root),
            ready_for_manual_release=all(check.status in {"passed", "skipped"} for check in checks),
            checks=checks,
        )

    def write_release_report(self, version: str, content: str) -> ReleaseReportWriteResponse:
        normalized_version = version.strip()
        if not normalized_version or len(normalized_version) > 64:
            raise UnsafeReleaseReportError("version must contain from 1 to 64 characters")
        if not all(character.isalnum() or character in {".", "_", "-"} for character in normalized_version):
            raise UnsafeReleaseReportError("version may contain only letters, numbers, '.', '_' and '-'")
        if not content.strip():
            raise ValueError("report content cannot be empty")
        destination = self.root / "docs" / "generated" / f"release-readiness-{normalized_version}.md"
        destination.parent.mkdir(parents=True, exist_ok=True)
        previous = destination.read_text(encoding="utf-8") if destination.exists() else ""
        created = not destination.exists()
        encoded = content.encode("utf-8")
        destination.write_bytes(encoded)
        relative = self._relative_path(destination)
        diff = "".join(
            difflib.unified_diff(
                previous.splitlines(keepends=True),
                content.splitlines(keepends=True),
                fromfile=f"a/{relative}",
                tofile=f"b/{relative}",
            )
        )
        diff_truncated = len(diff) > self._maximum_diff_output_characters
        if diff_truncated:
            diff = diff[: self._maximum_diff_output_characters] + "\n[diff truncated]\n"
        return ReleaseReportWriteResponse(
            path=relative,
            created=created,
            bytes_written=len(encoded),
            sha256=hashlib.sha256(encoded).hexdigest(),
            diff=diff,
            diff_truncated=diff_truncated,
        )

    def _git_diff_check(self) -> ReleaseCheckResult:
        return self._check("git_diff_check", ["git", "-C", str(self.root), "diff", "--check"], self.root, 15)

    def _python_tests(self) -> ReleaseCheckResult:
        server_root = self.root / "MCPServer"
        return self._check("mcp_python_tests", [sys.executable, "-m", "pytest", "-q"], server_root, 120)

    def _swift_syntax_check(self) -> ReleaseCheckResult:
        source_paths = [
            self.root / "AIAdvent" / "App" / "Agent.swift",
            self.root / "AIAdvent" / "App" / "AIAdventModel.swift",
            self.root / "AIAdvent" / "App" / "AIAdventRequestViewModel.swift",
            self.root / "AIAdvent" / "Mac" / "AIAdventMacApp.swift",
            self.root / "AIAdvent" / "Mac" / "AIAdventDesktopView.swift",
        ]
        existing_paths = [str(path) for path in source_paths if path.is_file()]
        if not existing_paths:
            return ReleaseCheckResult(
                name="swift_syntax",
                status="skipped",
                command="swiftc -parse <core Swift files>",
                details="Core Swift source files are unavailable in this project root.",
                duration_milliseconds=0,
            )
        return self._check("swift_syntax", ["swiftc", "-parse", *existing_paths], self.root, 60)

    def _check(self, name: str, command: list[str], cwd: Path, timeout: int) -> ReleaseCheckResult:
        started_at = time.monotonic()
        display_command = " ".join(command)
        try:
            completed = self._command_runner(command, cwd, timeout)
            details = (completed.stdout or completed.stderr).strip() or "Completed without output."
            status = "passed" if completed.returncode == 0 else "failed"
        except (OSError, subprocess.TimeoutExpired) as error:
            status = "failed"
            details = str(error)
        return ReleaseCheckResult(
            name=name,
            status=status,
            command=display_command,
            details=details[:4_000],
            duration_milliseconds=max(0, int((time.monotonic() - started_at) * 1_000)),
        )

    def _git(self, arguments: list[str]) -> str:
        completed = self._command_runner(["git", "-C", str(self.root), *arguments], self.root, 20)
        if completed.returncode != 0:
            details = (completed.stderr or completed.stdout).strip() or "Git command failed."
            raise RuntimeError(details)
        return completed.stdout

    def _recent_commits(self) -> list[ReleaseCommit]:
        output = self._git(["log", "-8", "--format=%h%x09%s"])
        commits: list[ReleaseCommit] = []
        for line in output.splitlines():
            short_hash, separator, subject = line.partition("\t")
            if separator:
                commits.append(ReleaseCommit(short_hash=short_hash, subject=subject))
        return commits

    def _app_version(self) -> tuple[str, str | None]:
        info_plist = self.root / "AIAdvent" / "Info.plist"
        if not info_plist.is_file():
            return "0.0.0-unavailable", None
        try:
            with info_plist.open("rb") as file:
                values = plistlib.load(file)
        except (OSError, plistlib.InvalidFileException):
            return "0.0.0-unavailable", None
        version = self._resolve_xcode_build_setting(
            str(values.get("CFBundleShortVersionString", "0.0.0-unavailable")),
            "MARKETING_VERSION",
        )
        build_value = values.get("CFBundleVersion")
        build = self._resolve_xcode_build_setting(str(build_value), "CURRENT_PROJECT_VERSION") if build_value is not None else None
        return version, build

    def _resolve_xcode_build_setting(self, value: str, setting: str) -> str:
        if value not in {f"$({setting})", f"${{{setting}}}"}:
            return value
        project_file = self.root / "AIAdvent.xcodeproj" / "project.pbxproj"
        if not project_file.is_file():
            return value
        contents = project_file.read_text(encoding="utf-8", errors="replace")
        match = re.search(rf"\b{re.escape(setting)}\s*=\s*([^;]+);", contents)
        return match.group(1).strip() if match else value

    def _release_documents(self) -> list[ReleaseDocument]:
        documents: list[ReleaseDocument] = []
        for relative in self._release_document_paths:
            path = self.root / relative
            if not path.is_file():
                continue
            content = path.read_text(encoding="utf-8", errors="replace")
            truncated = len(content) > self._maximum_document_characters
            documents.append(
                ReleaseDocument(
                    path=relative,
                    excerpt=content[: self._maximum_document_characters],
                    truncated=truncated,
                )
            )
        return documents

    def _ensure_root(self) -> None:
        if not self.root.is_dir() or not (self.root / ".git").exists():
            raise ValueError(f"configured release project root is not a Git repository: {self.root}")

    @staticmethod
    def _run_command(command: list[str], cwd: Path, timeout: int) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            command,
            cwd=cwd,
            check=False,
            capture_output=True,
            text=True,
            timeout=timeout,
        )

    def _relative_path(self, path: Path) -> str:
        return str(path.relative_to(self.root)).replace(os.sep, "/")
