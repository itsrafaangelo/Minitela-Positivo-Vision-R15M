#!/usr/bin/env python3
"""Falha se a chave da OpenWeather ou arquivos locais de segredo entrarem no git."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FORBIDDEN_NAMES = {".env", "settings.json"}
KEY_ASSIGN = re.compile(
    r"""(?ix)
    (OPENWEATHER_API_KEY|apiKey)\s*[:=]\s*['\"]?([A-Za-z0-9]{16,})
    """
)
ALLOWED_VALUES = {"abc123", "chave", "chave-nova", "chave-atualizada"}


def tracked_files() -> list[str]:
    result = subprocess.run(
        ["git", "ls-files"],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )
    return [line for line in result.stdout.splitlines() if line]


def main() -> None:
    problems: list[str] = []
    for relative in tracked_files():
        name = Path(relative).name
        if name in FORBIDDEN_NAMES or name.startswith(".env") and name != ".env.example":
            problems.append(f"arquivo local no git: {relative}")
            continue
        path = ROOT / relative
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for match in KEY_ASSIGN.finditer(text):
            value = match.group(2)
            if value in ALLOWED_VALUES:
                continue
            problems.append(f"possível chave em {relative}")
    if problems:
        print("A chave da API OpenWeather não pode ir para o git:", file=sys.stderr)
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        raise SystemExit(1)
    print("nenhum segredo da OpenWeather no git")


if __name__ == "__main__":
    main()
