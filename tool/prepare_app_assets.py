#!/usr/bin/env python3
"""Rasteriza os SVGs atuais e copia o ACF compilado para os assets do app."""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def run(script: Path) -> None:
    subprocess.run([sys.executable, str(script)], check=True, cwd=script.parent)


def main() -> None:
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
