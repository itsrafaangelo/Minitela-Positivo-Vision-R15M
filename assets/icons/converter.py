#!/usr/bin/env python3
"""Rasteriza os SVGs de assets/icons/svg para PNG no tamanho da minitela."""

from __future__ import annotations

import subprocess
import tempfile
from pathlib import Path

from PIL import Image

LANCZOS = getattr(getattr(Image, "Resampling", Image), "LANCZOS")

ROOT = Path(__file__).resolve().parent
SVG = ROOT / "svg"
PNG = ROOT / "png"
INK = "#183048"

# Tamanhos dos widgets AHMI atuais ou previstos no layout 240x240.
SIZES = {
    "clima/sol.svg": (90, 74),
    "clima/entre-nuvens.svg": (90, 74),
    "clima/nublado.svg": (90, 74),
    "clima/chuva.svg": (90, 74),
    "clima/lua.svg": (90, 74),
    "clima/lua-entre-nuvens.svg": (90, 74),
    "clima/neve.svg": (90, 74),
    "clima/vento.svg": (90, 74),
    "clima/desconhecido.svg": (90, 74),
    "clima/nascer-do-sol.svg": (28, 28),
    "clima/por-do-sol.svg": (28, 28),
    "sistema/bateria-vazia.svg": (73, 40),
    "sistema/bateria-baixa.svg": (73, 40),
    "sistema/bateria-media.svg": (73, 40),
    "sistema/bateria-75.svg": (73, 40),
    "sistema/bateria-cheia.svg": (73, 40),
    "sistema/bateria-carregando.svg": (73, 40),
    "sistema/wifi.svg": (28, 28),
    "sistema/wifi-desconectado.svg": (28, 28),
    "sistema/wifi-erro.svg": (28, 28),
    "sistema/bluetooth.svg": (28, 28),
    "sistema/bluetooth-desconectado.svg": (28, 28),
    "sistema/cpu.svg": (28, 28),
    "sistema/ram.svg": (28, 28),
    "sistema/gpu.svg": (28, 28),
    "sistema/temperatura.svg": (22, 22),
    "sistema/recebendo.svg": (22, 22),
    "sistema/enviando.svg": (22, 22),
}


def render_svg(svg_path: Path, canvas: tuple[int, int]) -> Image.Image:
    colored = svg_path.read_text(encoding="utf-8").replace("currentColor", INK)
    with tempfile.TemporaryDirectory() as tmp:
        tmp_svg = Path(tmp) / "icon.svg"
        tmp_png = Path(tmp) / "icon.png"
        tmp_svg.write_text(colored, encoding="utf-8")
        subprocess.run(
            [
                "magick",
                "-background",
                "none",
                "-density",
                "384",
                str(tmp_svg),
                f"PNG32:{tmp_png}",
            ],
            check=True,
        )
        icon = Image.open(tmp_png).convert("RGBA")

    bbox = icon.getbbox()
    if bbox:
        icon = icon.crop(bbox)

    pad = 4 if min(canvas) >= 40 else 2
    max_w = max(1, canvas[0] - pad * 2)
    max_h = max(1, canvas[1] - pad * 2)
    icon.thumbnail((max_w, max_h), LANCZOS)

    out = Image.new("RGBA", canvas, (0, 0, 0, 0))
    x = (canvas[0] - icon.width) // 2
    y = (canvas[1] - icon.height) // 2
    out.paste(icon, (x, y), icon)
    return out


def main() -> None:
    for rel, size in SIZES.items():
        src = SVG / rel
        dest = PNG / Path(rel).with_suffix(".png")
        dest.parent.mkdir(parents=True, exist_ok=True)
        render_svg(src, size).save(dest, "PNG")
        print(f"{rel} -> {dest.relative_to(ROOT)} {size[0]}x{size[1]}")

    empty = PNG / "clima" / "vazio.png"
    Image.new("RGBA", (90, 74), (0, 0, 0, 0)).save(empty, "PNG")
    print(f"vazio transparente -> {empty.relative_to(ROOT)} 90x74")


if __name__ == "__main__":
    main()
