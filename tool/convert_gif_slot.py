#!/usr/bin/env python3
"""Converte GIF ou imagem para um slot 240×240 da minitela."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageSequence

PAPER = (246, 241, 232, 255)
SIZE = (240, 240)
LANCZOS = getattr(getattr(Image, "Resampling", Image), "LANCZOS")
ADAPTIVE = getattr(getattr(Image, "Palette", Image), "ADAPTIVE")

# Maior GIF de fábrica da minitela (slot 3).
MAX_GIF_BYTES = 1_450_785
# Maior quantidade de quadros de um GIF de fábrica.
MAX_GIF_FRAMES = 44
PALETTE_STEPS = (256, 128, 64, 32)


def fit(image: Image.Image, colors: int = 256) -> Image.Image:
    frame = image.convert("RGBA")
    canvas = Image.new("RGBA", SIZE, PAPER)
    frame.thumbnail(SIZE, LANCZOS)
    left = (SIZE[0] - frame.width) // 2
    top = (SIZE[1] - frame.height) // 2
    canvas.paste(frame, (left, top), frame)
    quantized = canvas.convert("P", palette=ADAPTIVE, colors=colors)
    return quantized


def load_frames(source: Path) -> tuple[list[Image.Image], list[int]]:
    image = Image.open(source)
    frames: list[Image.Image] = []
    durations: list[int] = []
    if getattr(image, "n_frames", 1) > 1:
        for frame in ImageSequence.Iterator(image):
            durations.append(max(20, int(frame.info.get("duration", 100))))
            frames.append(frame.convert("RGBA"))
        return frames, durations
    image.seek(0)
    return [image.convert("RGBA")], [100]


def thin_frames(
    frames: list[Image.Image],
    durations: list[int],
    keep: int,
) -> tuple[list[Image.Image], list[int]]:
    if keep >= len(frames) or keep < 1:
        return frames, durations
    chosen: list[Image.Image] = []
    merged: list[int] = []
    total = len(frames)
    for index in range(keep):
        start = round(index * total / keep)
        end = round((index + 1) * total / keep)
        if end <= start:
            end = start + 1
        chosen.append(frames[start])
        merged.append(max(20, sum(durations[start:end])))
    return chosen, merged


def save_gif(
    frames: list[Image.Image],
    durations: list[int],
    dest: Path,
    colors: int,
) -> None:
    fitted = [fit(frame, colors=colors) for frame in frames]
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_name(f"{dest.stem}.tmp.gif")
    if len(fitted) == 1:
        fitted[0].save(tmp, format="GIF", optimize=True)
    else:
        fitted[0].save(
            tmp,
            format="GIF",
            save_all=True,
            append_images=fitted[1:],
            duration=durations,
            loop=0,
            disposal=2,
            optimize=True,
        )
    tmp.replace(dest)


def convert(
    source: Path,
    dest: Path,
    *,
    max_bytes: int = MAX_GIF_BYTES,
    max_frames: int = MAX_GIF_FRAMES,
) -> None:
    frames, durations = load_frames(source)
    keep = min(len(frames), max_frames)
    last_size = 0
    while keep >= 1:
        current_frames, current_durations = thin_frames(frames, durations, keep)
        for colors in PALETTE_STEPS:
            save_gif(current_frames, current_durations, dest, colors)
            last_size = dest.stat().st_size
            if last_size <= max_bytes:
                if keep < len(frames) or colors < 256:
                    print(
                        f"comprimido {dest.name}: {last_size} bytes, "
                        f"{keep} quadro(s), {colors} cores"
                    )
                return
        if keep == 1:
            break
        keep = max(1, keep // 2)
    raise SystemExit(
        f"{source.name} continua com {last_size} bytes depois da compressão; "
        f"o máximo da minitela é {max_bytes} bytes."
    )


def empty(dest: Path) -> None:
    Image.new("RGBA", SIZE, PAPER).convert("P", palette=ADAPTIVE).save(
        dest, format="GIF"
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("dest")
    parser.add_argument("source", nargs="?")
    parser.add_argument("--empty", action="store_true")
    parser.add_argument("--max-bytes", type=int, default=MAX_GIF_BYTES)
    parser.add_argument("--max-frames", type=int, default=MAX_GIF_FRAMES)
    args = parser.parse_args()
    dest = Path(args.dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    if args.empty:
        empty(dest)
        return
    if not args.source:
        raise SystemExit("informe o arquivo de origem")
    convert(
        Path(args.source),
        dest,
        max_bytes=args.max_bytes,
        max_frames=args.max_frames,
    )


if __name__ == "__main__":
    main()
