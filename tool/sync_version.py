#!/usr/bin/env python3
"""Atualiza a versão do app a partir dos commits convencionais."""

from __future__ import annotations

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PUBSPEC = ROOT / "pubspec.yaml"
APP_VERSION = ROOT / "lib" / "src" / "config" / "app_version.dart"
INNO = ROOT / "packaging" / "windows" / "minitela.iss"


def git_log() -> list[str]:
    result = subprocess.run(
        ["git", "log", "--reverse", "--pretty=%s"],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )
    return [line.strip() for line in result.stdout.splitlines() if line.strip()]


def bump(messages: list[str]) -> tuple[int, int, int, int]:
    major, minor, patch = 1, 0, 0
    for index, message in enumerate(messages):
        if index == 0:
            continue
        breaking = "BREAKING CHANGE" in message or re.match(
            r"^[a-z]+(\([^)]+\))?!:", message
        )
        if breaking:
            major += 1
            minor = 0
            patch = 0
            continue
        if message.startswith("feat"):
            minor += 1
            patch = 0
            continue
        patch += 1
    return major, minor, patch, max(1, len(messages))


def replace_line(path: Path, pattern: str, replacement: str) -> None:
    text = path.read_text(encoding="utf-8")
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.M)
    if count != 1:
        raise SystemExit(f"não achei a versão em {path}")
    path.write_text(updated, encoding="utf-8")


def main() -> None:
    major, minor, patch, build = bump(git_log())
    version = f"{major}.{minor}.{patch}"
    replace_line(PUBSPEC, r"^version:\s*.*$", f"version: {version}+{build}")
    replace_line(
        APP_VERSION,
        r"^const appVersion = '.*';$",
        f"const appVersion = '{version}';",
    )
    replace_line(INNO, r'^#define MyAppVersion ".*"$', f'#define MyAppVersion "{version}"')
    print(f"{version}+{build}")


if __name__ == "__main__":
    main()
