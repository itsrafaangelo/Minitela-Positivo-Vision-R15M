#!/usr/bin/env python3
"""Compila file.zip em Texture.acf com o AHMISimGenDemo_og.exe do projeto."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TOOLCHAIN = ROOT / "toolchain" / "Gen"
COMPILER = TOOLCHAIN / "AHMISimGenDemo_og.exe"
SOURCE_ZIP = ROOT / "file.zip"
WORK_ZIP = TOOLCHAIN / "file.zip"
OUT_DIR = TOOLCHAIN / "ACF"
ASSET_DIR = ROOT.parent / "assets" / "acf"


def wine_command() -> list[str]:
    wine = shutil.which("wine") or shutil.which("wine64")
    if wine:
        return [wine]
    proton = Path.home() / ".local/share/Steam/steamapps/common/Proton - Experimental/files/bin/wine"
    if proton.exists():
        return [str(proton)]
    raise SystemExit(
        "O compilador AHMI é um executável Windows. "
        "Instale o Wine ou rode este script no Windows."
    )


def compiler_command() -> list[str]:
    if os.name == "nt":
        return [str(COMPILER)]
    return [*wine_command(), str(COMPILER)]


def main() -> None:
    if not COMPILER.exists():
        raise SystemExit(f"Compilador ausente: {COMPILER}")
    if not SOURCE_ZIP.exists():
        raise SystemExit(f"file.zip ausente: {SOURCE_ZIP}")

    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True)
    shutil.copy2(SOURCE_ZIP, WORK_ZIP)

    env = os.environ.copy()
    env.setdefault("WINEDEBUG", "-all")
    env.setdefault("DISPLAY", ":0")
    env.setdefault("WINEDLLOVERRIDES", "d3dx9_41=n")
    env.setdefault(
        "WINEPREFIX",
        str(ROOT / "wineprefix-proton")
        if (ROOT / "wineprefix-proton").exists()
        else env.get("WINEPREFIX", str(Path.home() / ".wine")),
    )
    command = [
        *compiler_command(),
        "-f",
        "file.zip",
        "-m",
        "2",
        "-c",
        "0",
        "-e",
        "0",
        "-d",
        "1",
        "-o",
        "ACF",
    ]
    print(" ".join(command))
    result = subprocess.run(
        command,
        cwd=TOOLCHAIN,
        input="13\n",
        text=True,
        env=env,
        check=False,
    )
    if result.returncode != 0:
        raise SystemExit(f"O compilador AHMI saiu com código {result.returncode}")

    produced = OUT_DIR / "Texture.acf"
    if not produced.exists():
        matches = list(OUT_DIR.rglob("Texture.acf"))
        if not matches:
            raise SystemExit("O compilador não gerou Texture.acf")
        produced = matches[0]

    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(produced, ROOT / "Texture.acf")
    shutil.copy2(produced, ASSET_DIR / "Texture.acf")
    shutil.copy2(SOURCE_ZIP, ASSET_DIR / "file.zip")
    print(f"Texture.acf {produced.stat().st_size} bytes")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
