#!/usr/bin/env python3
"""Rebuild the factory Climate page as a 240x240 current-weather widget."""

from __future__ import annotations

import copy
import json
import shutil
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw

LANCZOS = getattr(getattr(Image, "Resampling", Image), "LANCZOS")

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

DARK = "rgba(36,48,68,1)"
TEMP = "rgba(184,92,56,1)"
LIGHT_BG = (246, 241, 232, 255)
HEADER = (231, 211, 192, 255)
LINE = (196, 176, 154, 255)
ACCENT = (184, 92, 56, 255)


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
            "src": "\\Inconsolata-15-bold-null-full-Portuguese.png",
            "w": 15,
            "h": 15,
            "paddingX": 3,
            "paddingY": 3,
            "W": 21,
            "H": 21,
            "fontRange": "Portuguese",
            "alphaType": 0,
            "paddingRatio": 1.3,
        }
        info["spacing"] = -8
        info["halfSpacing"] = -8
    return widget


GIF_NAMES = (
    "1i1h1e37393671471.gif",
    "1h1k1e37393671464.gif",
    "1h1m1e37393671466.gif",
)


def sync_gifs(project: Path, data: dict) -> None:
    """Keep all frames of each slot GIF and sync widget slices and delays."""
    for page_index, name in enumerate(GIF_NAMES, start=4):
        src = project / name
        image = Image.open(src)
        frame_count = max(1, getattr(image, "n_frames", 1))
        durations: list[int] = []
        for idx in range(frame_count):
            image.seek(idx)
            durations.append(max(20, int(image.info.get("duration", 100))))

        page = data["pageList"][page_index]
        for canvas in page.get("canvasList", []):
            for sub in canvas.get("subCanvasList", []):
                for widget in sub.get("widgetList", []):
                    if widget.get("subType") != "MyGIF":
                        continue
                    info = widget["info"]
                    info["delays"] = durations
                    tex = widget["texList"][0]
                    slices = tex.get("slices") or []
                    if not slices:
                        continue
                    template = slices[0]
                    new_slices = []
                    for idx in range(frame_count):
                        slice_ = copy.deepcopy(template)
                        slice_["imgSrc"] = (
                            f"{RESOURCE_PREFIX}/r-{page_index}-0-0-0-{idx}.png"
                        )
                        slice_["originSrc"] = f"{RESOURCE_PREFIX}/{name}_{idx}"
                        new_slices.append(slice_)
                    tex["slices"] = new_slices
                    tex["currentSliceIdx"] = 0


def paint_background(path: Path) -> None:
    image = Image.new("RGBA", (240, 240), LIGHT_BG)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 239, 31), fill=HEADER)
    draw.rectangle((0, 0, 3, 31), fill=ACCENT)
    draw.line((8, 31, 231, 31), fill=LINE, width=1)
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
    image = image.resize((size, size), LANCZOS)
    image.save(project / dest_name)
    slice_ = copy.deepcopy(widget["texList"][0]["slices"][0])
    slice_["imgName"] = name
    slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
    slice_["originSrc"] = slice_["imgSrc"]
    widget["texList"][0]["slices"] = [slice_]
    widget["texList"][0]["currentSliceIdx"] = 0
    return widget


def mode_slide(template: dict, *, widget_id: str, name: str, visible: Image.Image,
               dest_on: str, dest_off: str, left: int, top: int, width: int,
               height: int, w_id: int, abs_left: int, abs_top: int,
               show_when_wrapped: bool, project: Path) -> dict:
    """MySlide whose slice follows Climate_Wrap: 0 compact, 1 wrapped."""
    widget = copy.deepcopy(template)
    widget["id"] = widget_id
    widget["name"] = name
    widget["tag"] = "Climate_Wrap"
    widget["wId"] = w_id
    widget["zIndex"] = 3
    info = widget["info"]
    info["left"] = left
    info["top"] = top
    info["width"] = width
    info["height"] = height
    info["absoluteLeft"] = abs_left
    info["absoluteTop"] = abs_top
    visible.save(project / dest_on)
    Image.new("RGBA", visible.size, (0, 0, 0, 0)).save(project / dest_off)
    slice_on = copy.deepcopy(widget["texList"][0]["slices"][0])
    slice_off = copy.deepcopy(slice_on)
    slice_on["imgName"] = name
    slice_on["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_on}"
    slice_on["originSrc"] = slice_on["imgSrc"]
    slice_off["imgName"] = f"{name}_off"
    slice_off["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_off}"
    slice_off["originSrc"] = slice_off["imgSrc"]
    slices = [slice_off, slice_on] if show_when_wrapped else [slice_on, slice_off]
    widget["texList"][0]["slices"] = slices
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


def ensure_number_tag(
    tags: list[dict],
    template: dict,
    *,
    name: str,
    register: int,
    init: int = 0,
    store: bool = False,
) -> None:
    for tag in tags:
        if tag.get("indexOfRegister") == register:
            tag["name"] = name
            tag["showName"] = {"zh": name, "en": name}
            tag["valueType"] = 0
            tag["initValue"] = init
            tag["store"] = store
            tag["register"] = True
            return
    tag = copy.deepcopy(template)
    tag["name"] = name
    tag["showName"] = {"zh": name, "en": name}
    tag["indexOfRegister"] = register
    tag["valueType"] = 0
    tag["initValue"] = init
    tag["store"] = store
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

    current["y"] = 32
    current["w"] = 240
    current["h"] = 208
    icon, city_w, temp_w, *_ = current["subCanvasList"][0]["widgetList"]
    icon["info"]["left"] = 6
    icon["info"]["top"] = 4
    icon["info"]["width"] = 78
    icon["info"]["height"] = 64
    icon["info"]["absoluteLeft"] = 6
    icon["info"]["absoluteTop"] = 36
    install_weather_icons(project, icon)
    city_w["info"].update({
        "left": 92,
        "top": 6,
        "width": 136,
        "height": 24,
        "fontColor": DARK,
        "align": "left",
        "originX": "left",
        "absoluteLeft": 92,
        "absoluteTop": 38,
        "text": "Maricá",
    })
    temp_w["info"].update({
        "left": 92,
        "top": 30,
        "width": 136,
        "height": 36,
        "fontSize": 30,
        "fontColor": TEMP,
        "absoluteLeft": 92,
        "absoluteTop": 62,
        "text": "30.5°",
    })
    city_line1 = clone_text(
        city,
        widget_id="3.1.0.3",
        name="city_line1",
        tag="Weather_City_1",
        w_id=15,
        text="",
        left=92,
        top=6,
        width=136,
        height=24,
        font_size=22,
        font_range="Portuguese",
        color=DARK,
        align="left",
        abs_left=92,
        abs_top=38,
    )
    city_line1["info"]["originX"] = "left"
    city_line2 = clone_text(
        city,
        widget_id="3.1.0.4",
        name="city_line2",
        tag="Weather_City_2",
        w_id=16,
        text="",
        left=92,
        top=28,
        width=136,
        height=24,
        font_size=22,
        font_range="Portuguese",
        color=DARK,
        align="left",
        abs_left=92,
        abs_top=60,
    )
    city_line2["info"]["originX"] = "left"
    temp_wrap = clone_text(
        city,
        widget_id="3.1.0.5",
        name="temp_wrap",
        tag="Weather_Temp_Wrap",
        w_id=17,
        text="",
        left=92,
        top=52,
        width=136,
        height=36,
        font_size=30,
        font_range="weather",
        color=TEMP,
        align="left",
        abs_left=92,
        abs_top=84,
    )
    current["subCanvasList"][0]["widgetList"] = [
        icon, city_w, temp_w, city_line1, city_line2, temp_wrap,
    ]

    # One body canvas avoids the firmware pushing a second canvas down when it
    # overlaps the temperature block.
    # Compact divider sits 8px below the weather icon (36+64=100 -> 108).
    # Wrapped divider sits 8px below the wrapped temp (84+36=120 -> 128).
    # Humidity ink starts 8px below the divider; font 15 paddingY 3 pulls tops up.
    fields = [
        ("humidity", "Weather_2_Temp_Desc", "Umidade 81%", 12, 81, 216, 12, 113, 15, "left"),
        ("feels", "Weather_3_Temp_Desc", "Sensação 32.0°", 12, 100, 216, 12, 132, 15, "left"),
        ("tmin", "forecastTemp1", "Mín 28.0°", 12, 119, 108, 12, 151, 15, "left"),
        ("tmax", "forecastTemp2", "Máx 31.4°", 120, 119, 108, 120, 151, 15, "left"),
        ("sunrise", "Weather_Sunrise", "Nascer 05:12", 38, 141, 190, 38, 173, 15, "left"),
        ("sunset", "Weather_Sunset", "Pôr 18:41", 38, 165, 190, 38, 197, 15, "left"),
        ("humidity_wrap", "Weather_Humidity_Wrap", "", 12, 101, 216, 12, 133, 15, "left"),
        ("feels_wrap", "Weather_Feels_Wrap", "", 12, 120, 216, 12, 152, 15, "left"),
        ("tmin_wrap", "Weather_Min_Wrap", "", 12, 139, 108, 12, 171, 15, "left"),
        ("tmax_wrap", "Weather_Max_Wrap", "", 120, 139, 108, 120, 171, 15, "left"),
        ("sunrise_wrap", "Weather_Sunrise_Wrap", "", 38, 161, 190, 38, 193, 15, "left"),
        ("sunset_wrap", "Weather_Sunset_Wrap", "", 38, 185, 190, 38, 217, 15, "left"),
    ]
    widgets = list(current["subCanvasList"][0]["widgetList"])
    for index, (name, tag, text, left, top_y, width, abs_left, abs_top, font_size, align) in enumerate(fields):
        widgets.append(clone_text(
            city,
            widget_id=f"3.1.0.{6 + index}",
            name=name,
            tag=tag,
            w_id=25 + index,
            text=text,
            left=left,
            top=top_y,
            width=width,
            height=20 if font_size < 22 else 28,
            font_size=font_size,
            font_range="Portuguese",
            color=DARK,
            align=align,
            abs_left=abs_left,
            abs_top=abs_top,
        ))
    detail_start = 6
    for widget in widgets[detail_start:]:
        widget["info"]["verticalAlign"] = "top"
    for index in (4, 5, 10, 11):
        widgets[detail_start + index]["info"]["verticalAlign"] = "middle"
        widgets[detail_start + index]["info"]["height"] = 20

    rule = Image.new("RGBA", (216, 2), (0, 0, 0, 0))
    ImageDraw.Draw(rule).line((0, 0, 215, 0), fill=LINE, width=1)
    sunrise_img = Image.open(ICON_DIR / "nascer-do-sol.png").convert("RGBA")
    sunrise_img = sunrise_img.resize((20, 20), LANCZOS)
    sunset_img = Image.open(ICON_DIR / "por-do-sol.png").convert("RGBA")
    sunset_img = sunset_img.resize((20, 20), LANCZOS)
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.18",
        name="rule_compact",
        visible=rule,
        dest_on="r-3-1-rule.png",
        dest_off="r-3-1-rule-off.png",
        left=12,
        top=76,
        width=216,
        height=2,
        w_id=19,
        abs_left=12,
        abs_top=108,
        show_when_wrapped=False,
        project=project,
    ))
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.19",
        name="rule_wrap",
        visible=rule,
        dest_on="r-3-1-rule-wrap.png",
        dest_off="r-3-1-rule-wrap-off.png",
        left=12,
        top=96,
        width=216,
        height=2,
        w_id=20,
        abs_left=12,
        abs_top=128,
        show_when_wrapped=True,
        project=project,
    ))
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.20",
        name="sunrise_icon",
        visible=sunrise_img,
        dest_on="r-3-1-sunrise.png",
        dest_off="r-3-1-sunrise-off.png",
        left=12,
        top=141,
        width=20,
        height=20,
        w_id=21,
        abs_left=12,
        abs_top=173,
        show_when_wrapped=False,
        project=project,
    ))
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.21",
        name="sunset_icon",
        visible=sunset_img,
        dest_on="r-3-1-sunset.png",
        dest_off="r-3-1-sunset-off.png",
        left=12,
        top=165,
        width=20,
        height=20,
        w_id=22,
        abs_left=12,
        abs_top=197,
        show_when_wrapped=False,
        project=project,
    ))
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.22",
        name="sunrise_icon_wrap",
        visible=sunrise_img,
        dest_on="r-3-1-sunrise-wrap.png",
        dest_off="r-3-1-sunrise-wrap-off.png",
        left=12,
        top=161,
        width=20,
        height=20,
        w_id=23,
        abs_left=12,
        abs_top=193,
        show_when_wrapped=True,
        project=project,
    ))
    widgets.append(mode_slide(
        icon,
        widget_id="3.1.0.23",
        name="sunset_icon_wrap",
        visible=sunset_img,
        dest_on="r-3-1-sunset-wrap.png",
        dest_off="r-3-1-sunset-wrap-off.png",
        left=12,
        top=185,
        width=20,
        height=20,
        w_id=24,
        abs_left=12,
        abs_top=217,
        show_when_wrapped=True,
        project=project,
    ))
    current["subCanvasList"][0]["widgetList"] = widgets
    page["canvasList"] = [top, current]
    page["backgroundColor"] = "rgb(246,241,232)"

    ensure_tag(data["tagList"], tag_template, name="Weather_Sunrise", register=1114)
    ensure_tag(data["tagList"], tag_template, name="Weather_Sunset", register=1121)
    ensure_number_tag(data["tagList"], tag_template, name="Climate_Wrap", register=1146)
    ensure_tag(data["tagList"], tag_template, name="Weather_City_1", register=1147)
    ensure_tag(data["tagList"], tag_template, name="Weather_City_2", register=1148)
    ensure_tag(data["tagList"], tag_template, name="Weather_Temp_Wrap", register=1149)
    ensure_tag(data["tagList"], tag_template, name="Weather_Humidity_Wrap", register=1151)
    ensure_tag(data["tagList"], tag_template, name="Weather_Feels_Wrap", register=1152)
    ensure_tag(data["tagList"], tag_template, name="Weather_Min_Wrap", register=1153)
    ensure_tag(data["tagList"], tag_template, name="Weather_Max_Wrap", register=1154)
    ensure_tag(data["tagList"], tag_template, name="Weather_Sunrise_Wrap", register=1155)
    ensure_tag(data["tagList"], tag_template, name="Weather_Sunset_Wrap", register=1156)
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
    sync_gifs(PROJECT, data)
    (PROJECT / "data.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    write_zip(PROJECT, OUT_ZIP)


if __name__ == "__main__":
    main()
