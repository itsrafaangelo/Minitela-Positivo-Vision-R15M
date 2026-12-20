#!/usr/bin/env python3
"""Rebuild the factory Climate page as a 240x240 current-weather widget."""

from __future__ import annotations

import copy
import json
import shutil
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent
FACTORY_ZIP = ROOT / "factory" / "file.zip"
PROJECT = ROOT / "project"
OUT_ZIP = ROOT / "file.zip"
ICON_DIR = ROOT.parent / "assets" / "icons" / "png" / "clima"
RESOURCE_PREFIX = "/project/67004c7703ad6966e4fe0d13/resources"

WEATHER_FRAMES = (
    ("Sol", "sol.png"),
    ("EntreNuvens", "entre-nuvens.png"),
    ("Nublado", "nublado.png"),
    ("Chuva", "chuva.png"),
    ("Lua", "lua.png"),
    ("LuaNuvens", "lua-entre-nuvens.png"),
    ("Neve", "neve.png"),
    ("Vento", "vento.png"),
    ("Desconhecido", "desconhecido.png"),
)

DARK = "rgba(24,40,64,1)"
TEMP = "rgba(16,84,148,1)"
LIGHT_BG = (236, 242, 248, 255)
HEADER = (214, 226, 238, 255)
LINE = (120, 150, 180, 255)


def clone_text(template: dict, *, widget_id: str, name: str, tag: str, w_id: int,
               text: str, left: int, top: int, width: int, height: int,
               font_size: int, font_range: str, color: str, align: str,
               abs_left: int, abs_top: int) -> dict:
    widget = copy.deepcopy(template)
    widget["id"] = widget_id
    widget["name"] = name
    widget["tag"] = tag
    widget["wId"] = w_id
    widget["zIndex"] = 3
    info = widget["info"]
    info["text"] = text
    info["left"] = left
    info["top"] = top
    info["width"] = width
    info["height"] = height
    info["fontSize"] = font_size
    info["fontRange"] = font_range
    info["fontColor"] = color
    info["align"] = align
    info["absoluteLeft"] = abs_left
    info["absoluteTop"] = abs_top
    if font_size >= 30:
        widget["originFont"] = {
            "src": "\\Inconsolata-30-bold-null-full-weather.png",
            "w": 30,
            "h": 30,
            "paddingX": 5,
            "paddingY": 5,
            "W": 40,
            "H": 40,
            "fontRange": "weather",
            "alphaType": 0,
            "paddingRatio": 1.3,
        }
        info["spacing"] = -22
        info["halfSpacing"] = -13
    elif font_size >= 22:
        widget["originFont"] = {
            "src": "\\Inconsolata-22-bold-null-full-Portuguese.png",
            "w": 22,
            "h": 22,
            "paddingX": 4,
            "paddingY": 4,
            "W": 30,
            "H": 30,
            "fontRange": "Portuguese",
            "alphaType": 0,
            "paddingRatio": 1.3,
        }
        info["spacing"] = -10
        info["halfSpacing"] = -10
    else:
        widget["originFont"] = {
            "src": "\\Inconsolata-19-bold-null-full-weather.png",
            "w": 19,
            "h": 19,
            "paddingX": 3,
            "paddingY": 3,
            "W": 25,
            "H": 25,
            "fontRange": "weather",
            "alphaType": 0,
            "paddingRatio": 1.3,
        }
        info["spacing"] = -15
        info["halfSpacing"] = -9
    return widget


GIF_NAMES = (
    "1i1h1e37393671471.gif",
    "1h1k1e37393671464.gif",
    "1h1m1e37393671466.gif",
)


def shrink_gifs(project: Path, data: dict) -> None:
    """Keep one frame per slot so Texture.acf stays inside the 3 MB flash window."""
    for name in GIF_NAMES:
        src = project / name
        image = Image.open(src)
        image.seek(0)
        frame = image.convert("RGBA")
        frame.save(src, format="GIF")
    for page in data["pageList"]:
        for canvas in page.get("canvasList", []):
            for sub in canvas.get("subCanvasList", []):
                for widget in sub.get("widgetList", []):
                    if widget.get("subType") != "MyGIF":
                        continue
                    info = widget["info"]
                    delay = info.get("delay", 100)
                    info["delays"] = [delay]
                    tex = widget["texList"][0]
                    slices = tex.get("slices") or []
                    if slices:
                        tex["slices"] = [slices[0]]


def paint_background(path: Path) -> None:
    image = Image.new("RGBA", (240, 240), LIGHT_BG)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 239, 27), fill=HEADER)
    draw.line((8, 27, 231, 27), fill=LINE, width=1)
    draw.line((8, 108, 231, 108), fill=LINE, width=1)
    image.save(path)


def install_weather_icons(project: Path, icon: dict) -> None:
    slices = icon["texList"][0]["slices"]
    template = slices[0]
    new_slices = []
    for index, (name, filename) in enumerate(WEATHER_FRAMES):
        dest_name = f"r-3-1-0-0-{index}.png"
        shutil.copy(ICON_DIR / filename, project / dest_name)
        slice_ = copy.deepcopy(slices[index] if index < len(slices) else template)
        slice_["imgName"] = name
        slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
        slice_["originSrc"] = slice_["imgSrc"]
        new_slices.append(slice_)
    icon["texList"][0]["slices"] = new_slices
    icon["texList"][0]["currentSliceIdx"] = 2


def static_icon(template: dict, *, widget_id: str, name: str, filename: str,
                dest_name: str, left: int, top: int, size: int, w_id: int,
                abs_left: int, abs_top: int, project: Path) -> dict:
    widget = copy.deepcopy(template)
    widget["id"] = widget_id
    widget["name"] = name
    widget["tag"] = ""
    widget["wId"] = w_id
    widget["zIndex"] = 3
    info = widget["info"]
    info["left"] = left
    info["top"] = top
    info["width"] = size
    info["height"] = size
    info["absoluteLeft"] = abs_left
    info["absoluteTop"] = abs_top
    image = Image.open(ICON_DIR / filename).convert("RGBA")
    image = image.resize((size, size), Image.Resampling.LANCZOS)
    image.save(project / dest_name)
    slice_ = copy.deepcopy(widget["texList"][0]["slices"][0])
    slice_["imgName"] = name
    slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
    slice_["originSrc"] = slice_["imgSrc"]
    widget["texList"][0]["slices"] = [slice_]
    widget["texList"][0]["currentSliceIdx"] = 0
    return widget


def ensure_tag(tags: list[dict], template: dict, *, name: str, register: int) -> None:
    for tag in tags:
        if tag.get("indexOfRegister") == register:
            tag["name"] = name
            tag["showName"] = {"zh": name, "en": name}
            tag["valueType"] = 1
            tag["stringNum"] = 32
            tag["register"] = True
            return
    tag = copy.deepcopy(template)
    tag["name"] = name
    tag["showName"] = {"zh": name, "en": name}
    tag["indexOfRegister"] = register
    tag["valueType"] = 1
    tag["stringNum"] = 32
    tag["register"] = True
    tag["type"] = "custom"
    tags.append(tag)


def rebuild_climate(project: Path, data: dict) -> None:
    page = data["pageList"][3]
    top = page["canvasList"][0]
    current = page["canvasList"][1]
    city = copy.deepcopy(current["subCanvasList"][0]["widgetList"][1])
    temp = current["subCanvasList"][0]["widgetList"][2]
    tag_template = next(
        tag for tag in data["tagList"] if tag.get("indexOfRegister") == 1119
    )

    for widget in top["subCanvasList"][0]["widgetList"]:
        widget["info"]["fontColor"] = DARK

    current["y"] = 28
    current["h"] = 80
    icon, city_w, temp_w, *_ = current["subCanvasList"][0]["widgetList"]
    icon["info"]["left"] = 4
    icon["info"]["top"] = 2
    icon["info"]["width"] = 90
    icon["info"]["height"] = 74
    icon["info"]["absoluteLeft"] = 4
    icon["info"]["absoluteTop"] = 30
    install_weather_icons(project, icon)
    city_w["info"].update({
        "left": 98,
        "top": 6,
        "width": 134,
        "height": 28,
        "fontColor": DARK,
        "absoluteLeft": 98,
        "absoluteTop": 34,
        "text": "Maricá",
    })
    temp_w["info"].update({
        "left": 98,
        "top": 34,
        "width": 134,
        "height": 40,
        "fontSize": 30,
        "fontColor": TEMP,
        "absoluteLeft": 98,
        "absoluteTop": 62,
        "text": "30.5°",
    })
    current["subCanvasList"][0]["widgetList"] = [icon, city_w, temp_w]

    details = copy.deepcopy(page["canvasList"][2])
    details["id"] = "3.2"
    details["name"] = "details"
    details["x"] = 0
    details["y"] = 108
    details["w"] = 240
    details["h"] = 132
    details["zIndex"] = 3
    fields = [
        ("humidity", "Weather_2_Temp_Desc", "Umidade 81%", 8, 6, 224, 8, 114, 22, "center"),
        ("feels", "Weather_3_Temp_Desc", "Sensação 32.0°", 8, 28, 224, 8, 136, 22, "center"),
        ("tmin", "forecastTemp1", "Mín 28.0°", 8, 52, 112, 8, 160, 22, "center"),
        ("tmax", "forecastTemp2", "Máx 31.4°", 120, 52, 112, 120, 160, 22, "center"),
        ("sunrise", "Weather_Sunrise", "Nascer 05:12", 34, 78, 198, 34, 186, 19, "left"),
        ("sunset", "Weather_Sunset", "Pôr 18:41", 34, 102, 198, 34, 210, 19, "left"),
    ]
    widgets = []
    for index, (name, tag, text, left, top_y, width, abs_left, abs_top, font_size, align) in enumerate(fields):
        widgets.append(clone_text(
            city,
            widget_id=f"3.2.0.{index}",
            name=name,
            tag=tag,
            w_id=7 + index,
            text=text,
            left=left,
            top=top_y,
            width=width,
            height=22 if font_size < 22 else 28,
            font_size=font_size,
            font_range="Portuguese",
            color=DARK,
            align=align,
            abs_left=abs_left,
            abs_top=abs_top,
        ))
    widgets.append(static_icon(
        icon,
        widget_id="3.2.0.6",
        name="sunrise_icon",
        filename="nascer-do-sol.png",
        dest_name="r-3-2-sunrise.png",
        left=10,
        top=78,
        size=22,
        w_id=13,
        abs_left=10,
        abs_top=186,
        project=project,
    ))
    widgets.append(static_icon(
        icon,
        widget_id="3.2.0.7",
        name="sunset_icon",
        filename="por-do-sol.png",
        dest_name="r-3-2-sunset.png",
        left=10,
        top=102,
        size=22,
        w_id=14,
        abs_left=10,
        abs_top=210,
        project=project,
    ))
    details["subCanvasList"][0]["widgetList"] = widgets
    page["canvasList"] = [top, current, details]
    page["backgroundColor"] = "rgb(236,242,248)"

    ensure_tag(data["tagList"], tag_template, name="Weather_Sunrise", register=1114)
    ensure_tag(data["tagList"], tag_template, name="Weather_Sunset", register=1121)
    paint_background(project / "r-3-0.png")


def write_zip(project: Path, dest: Path) -> None:
    if dest.exists():
        dest.unlink()
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as zout:
        for path in sorted(project.iterdir()):
            zout.write(path, path.name)
    print(f"wrote {dest} ({dest.stat().st_size} bytes)")


def main() -> None:
    if PROJECT.exists():
        shutil.rmtree(PROJECT)
    PROJECT.mkdir(parents=True)
    with zipfile.ZipFile(FACTORY_ZIP) as zin:
        zin.extractall(PROJECT)

    data = json.loads((PROJECT / "data.json").read_text(encoding="utf-8"))
    rebuild_climate(PROJECT, data)
    shrink_gifs(PROJECT, data)
    (PROJECT / "data.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    write_zip(PROJECT, OUT_ZIP)


if __name__ == "__main__":
    main()
