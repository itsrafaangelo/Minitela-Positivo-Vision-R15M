#!/usr/bin/env python3
"""Copia as ferramentas de GIF e do ACF para o pacote do aplicativo."""

from __future__ import annotations

import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FACTORY_GIFS = (
    ("slot-1.gif", "1i1h1e37393671471.gif"),
    ("slot-2.gif", "1h1k1e37393671464.gif"),
    ("slot-3.gif", "1h1m1e37393671466.gif"),
)
PREFIXES = (
    "tool/convert_gif_slot.py",
    "tool/prepare_app_assets.py",
    "tool/gnome_colors.py",
    "ahmi/",
    "assets/icons/",
    "assets/gifs/",
    "assets/acf/",
)


def tracked_files() -> list[str]:
    result = subprocess.run(
        ["git", "ls-files", "-z"],
        cwd=ROOT,
        check=True,
        capture_output=True,
    )
    files = [item for item in result.stdout.decode().split("\0") if item]
    return [
        path
        for path in files
        if path in PREFIXES[:3] or path.startswith(PREFIXES[3:])
    ]


def seed_factory_gifs(dest: Path) -> None:
    factory_zip = dest / "ahmi" / "factory" / "file.zip"
    gif_dir = dest / "assets" / "gifs"
    gif_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(factory_zip) as archive:
        for slot_name, factory_name in FACTORY_GIFS:
            (gif_dir / slot_name).write_bytes(archive.read(factory_name))


def copy_file(relative: str, dest: Path) -> None:
    source = ROOT / relative
    if not source.is_file():
        return
    target = dest / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("uso: python3 tool/stage_runtime.py DESTINO")
    dest = Path(sys.argv[1]).resolve()
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)

    for relative in tracked_files():
        copy_file(relative, dest)

    acf = ROOT / "assets" / "acf" / "Texture.acf"
    version = ROOT / "assets" / "acf" / "firmware.version"
    if not acf.is_file() or acf.stat().st_size < 100_000:
        raise SystemExit("Texture.acf ausente para o pacote.")
    copy_file("assets/acf/Texture.acf", dest)
    if version.is_file():
        copy_file("assets/acf/firmware.version", dest)

    seed_factory_gifs(dest)
    python_src = ROOT / "dist" / "python-runtime"
    if (python_src / "bin" / "python3").is_file():
        shutil.copytree(python_src, dest / "python", dirs_exist_ok=True)

    stamp = "dev"
    pubspec = ROOT / "pubspec.yaml"
    if pubspec.is_file():
        for line in pubspec.read_text(encoding="utf-8").splitlines():
            if line.startswith("version:"):
                stamp = line.split(":", 1)[1].strip()
                break
    (dest / "runtime.stamp").write_text(f"{stamp}\n", encoding="utf-8")

    converter = dest / "tool" / "convert_gif_slot.py"
    compiler = dest / "ahmi" / "compile_acf.py"
    if not converter.is_file() or not compiler.is_file():
        raise SystemExit("O pacote ficou sem o conversor de GIF ou o compilador do ACF.")
    print(f"runtime em {dest}")


if __name__ == "__main__":
    main()
