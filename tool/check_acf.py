#!/usr/bin/env python3
"""Confere o Texture.acf compilado e, na action, os GIFs de fábrica."""

from __future__ import annotations

import argparse
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIN_BYTES = 100_000
MAX_BYTES = 6436 * 1024
FACTORY_GIFS = (
    "1i1h1e37393671471.gif",
    "1h1k1e37393671464.gif",
    "1h1m1e37393671466.gif",
)


def check_acf(path: Path) -> int:
    if not path.is_file():
        raise SystemExit(f"Texture.acf ausente: {path}")
    size = path.stat().st_size
    if size < MIN_BYTES:
        raise SystemExit(f"Texture.acf incompleto: {size} bytes")
    if size > MAX_BYTES:
        raise SystemExit(f"Texture.acf grande demais: {size} bytes")
    return size


def check_version(path: Path) -> int:
    if not path.is_file():
        raise SystemExit(f"firmware.version ausente: {path}")
    text = path.read_text(encoding="utf-8").strip()
    if not text.isdigit() or int(text) < 1:
        raise SystemExit(f"firmware.version inválido: {text!r}")
    return int(text)


def check_factory_gifs(project_zip: Path, factory_zip: Path) -> None:
    if not project_zip.is_file():
        raise SystemExit(f"file.zip ausente: {project_zip}")
    with zipfile.ZipFile(factory_zip) as factory, zipfile.ZipFile(project_zip) as built:
        for name in FACTORY_GIFS:
            original = factory.read(name)
            compiled = built.read(name)
            if compiled != original:
                raise SystemExit(f"A build trocou o GIF de fábrica {name}.")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--acf", default=str(ROOT / "assets" / "acf" / "Texture.acf"))
    parser.add_argument(
        "--version",
        default=str(ROOT / "assets" / "acf" / "firmware.version"),
    )
    parser.add_argument("--factory-gifs", action="store_true")
    parser.add_argument("--bundled")
    args = parser.parse_args()

    acf = Path(args.acf)
    size = check_acf(acf)
    version = check_version(Path(args.version))
    if args.factory_gifs:
        check_factory_gifs(ROOT / "ahmi" / "file.zip", ROOT / "ahmi" / "factory" / "file.zip")
    if args.bundled:
        bundled = Path(args.bundled)
        bundled_size = check_acf(bundled)
        if bundled_size != size:
            raise SystemExit(
                f"O Texture.acf do pacote ({bundled_size}) difere do compilado ({size})."
            )
    print(f"Texture.acf {size} bytes, firmware {version}")


if __name__ == "__main__":
    main()
