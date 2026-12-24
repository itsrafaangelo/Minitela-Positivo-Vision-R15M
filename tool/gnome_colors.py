#!/usr/bin/env python3
"""Lê as cores atuais do GNOME/libadwaita e imprime um JSON."""

from __future__ import annotations

import json
import re
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio  # noqa: E402

NAMED = (
    "window_bg_color",
    "window_fg_color",
    "view_bg_color",
    "headerbar_bg_color",
    "sidebar_bg_color",
    "card_bg_color",
    "dialog_bg_color",
)


def parse_css_color(raw: str) -> list[int] | None:
    value = raw.strip()
    if value == "white":
        return [255, 255, 255, 255]
    if value == "black":
        return [0, 0, 0, 255]
    hex_match = re.fullmatch(r"#([0-9a-fA-F]{6})", value)
    if hex_match:
        number = int(hex_match.group(1), 16)
        return [(number >> 16) & 255, (number >> 8) & 255, number & 255, 255]
    rgb = re.fullmatch(
        r"RGB\(\s*([0-9.]+)\s+([0-9.]+)\s+([0-9.]+)(?:\s*/\s*([0-9.]+)%)?\s*\)",
        value,
        re.IGNORECASE,
    )
    if rgb:
        alpha = 255 if rgb.group(4) is None else round(float(rgb.group(4)) * 255 / 100)
        return [round(float(rgb.group(1))), round(float(rgb.group(2))), round(float(rgb.group(3))), alpha]
    return None


def scheme_colors(css: str, dark: bool) -> dict[str, list[int]]:
    source = css
    if dark:
        marker = "@media (prefers-color-scheme: dark)"
        start = css.find(marker)
        source = css[start:] if start >= 0 else css
    else:
        marker = "@media (prefers-color-scheme: dark)"
        end = css.find(marker)
        source = css[:end] if end >= 0 else css
    found: dict[str, list[int]] = {}
    for name, raw in re.findall(r"@define-color\s+(\S+)\s+([^;]+);", source):
        if name not in NAMED or name in found:
            continue
        parsed = parse_css_color(raw)
        if parsed is not None:
            found[name] = parsed
    return found


def rgba_list(rgba) -> list[int]:
    return [
        round(rgba.red * 255),
        round(rgba.green * 255),
        round(rgba.blue * 255),
        round(rgba.alpha * 255),
    ]


def main() -> None:
    Adw.init()
    manager = Adw.StyleManager.get_default()
    dark = bool(manager.get_dark())
    css = bytes(
        Gio.File.new_for_uri("resource:///org/gnome/Adwaita/styles/gtk.css")
        .load_contents(None)[1]
    ).decode("utf-8", "replace")
    colors = scheme_colors(css, dark)
    missing = [name for name in NAMED if name not in colors]
    if missing:
        raise SystemExit(f"cores ausentes no libadwaita: {', '.join(missing)}")
    accent = rgba_list(manager.get_accent_color_rgba())
    payload = {
        "dark": dark,
        "accent": accent,
        "window": colors["window_bg_color"],
        "view": colors["view_bg_color"],
        "header": colors["headerbar_bg_color"],
        "sidebar": colors["sidebar_bg_color"],
        "card": colors["card_bg_color"],
        "dialog": colors["dialog_bg_color"],
        "text": colors["window_fg_color"],
    }
    json.dump(payload, sys.stdout)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
