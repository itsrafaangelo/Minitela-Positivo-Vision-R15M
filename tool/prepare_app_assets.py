#!/usr/bin/env python3
"""Rasteriza os SVGs atuais e copia o ACF compilado para os assets do app."""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION_FILE = ROOT / "assets" / "acf" / "firmware.version"


def run(script: Path) -> None:
    subprocess.run([sys.executable, str(script)], check=True, cwd=script.parent)


def ensure_firmware_version() -> None:
    VERSION_FILE.parent.mkdir(parents=True, exist_ok=True)
    if VERSION_FILE.exists() and VERSION_FILE.read_text(encoding="utf-8").strip().isdigit():
        return
    count = subprocess.run(
        ["git", "rev-list", "--count", "HEAD"],
        cwd=ROOT,
        check=False,
        capture_output=True,
        text=True,
    )
    version = count.stdout.strip() if count.returncode == 0 else "1"
    if not version.isdigit() or int(version) < 1:
        version = "1"
    VERSION_FILE.write_text(f"{version}\n", encoding="utf-8")


def main() -> None:
    ensure_firmware_version()
    run(ROOT / "assets" / "icons" / "converter.py")
    run(ROOT / "ahmi" / "build_project.py")
    run(ROOT / "ahmi" / "compile_acf.py")
    png_src = ROOT / "assets" / "icons" / "png"
    if not (png_src / "sistema" / "cpu.png").exists():
        raise SystemExit("A rasterização não gerou os PNGs do sistema.")
    acf = ROOT / "assets" / "acf" / "Texture.acf"
    if not acf.exists() or acf.stat().st_size < 100_000:
        raise SystemExit("Texture.acf não foi carregado nos assets.")
    print(f"assets prontos: {acf} ({acf.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
