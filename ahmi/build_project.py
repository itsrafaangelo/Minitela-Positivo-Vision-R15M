#!/usr/bin/env python3
"""Monta o file.zip da Minitela com os ícones atuais e as páginas desenhadas."""

from __future__ import annotations

import copy
import json
import shutil
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw

from build_climate import (
    DARK,
    FACTORY_ZIP,
    HEADER,
    LIGHT_BG,
    LINE,
    OUT_ZIP,
    PROJECT,
    clone_text,
    ensure_tag,
    rebuild_climate,
    shrink_gifs,
    write_zip,
)

ROOT = Path(__file__).resolve().parent
ICON_DIR = ROOT.parent / "assets" / "icons" / "png"
RESOURCE_PREFIX = "/project/67004c7703ad6966e4fe0d13/resources"

BATTERY_FRAMES = (
    ("BAT_0", "sistema/bateria-vazia.png"),
    ("BAT_1", "sistema/bateria-baixa.png"),
    ("BAT_2", "sistema/bateria-media.png"),
    ("BAT_3", "sistema/bateria-75.png"),
    ("BAT_4", "sistema/bateria-cheia.png"),
    ("BAT_5", "sistema/bateria-carregando.png"),
)
WIFI_FRAMES = (
    ("WIFI_OFF", "sistema/wifi-desconectado.png"),
    ("WIFI_ON", "sistema/wifi.png"),
)
BT_FRAMES = (
    ("BT_OFF", "sistema/bluetooth-desconectado.png"),
    ("BT_ON", "sistema/bluetooth.png"),
)


def paint_page(path: Path) -> None:
    image = Image.new("RGBA", (240, 240), LIGHT_BG)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 239, 27), fill=HEADER)
    draw.line((8, 27, 231, 27), fill=LINE, width=1)
    image.save(path)


def copy_icon(src: Path, dest: Path, size: tuple[int, int]) -> None:
    image = Image.open(src).convert("RGBA")
    if image.size != size:
        image = image.resize(size, Image.Resampling.LANCZOS)
    image.save(dest)


def slide_frames(widget: dict, frames: tuple[tuple[str, str], ...], prefix: str,
                 size: tuple[int, int], project: Path) -> None:
    template = widget["texList"][0]["slices"][0]
    slices = []
    for index, (name, filename) in enumerate(frames):
        dest_name = f"{prefix}-{index}.png"
        copy_icon(ICON_DIR / filename, project / dest_name, size)
        slice_ = copy.deepcopy(template)
        slice_["imgName"] = name
        slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
        slice_["originSrc"] = slice_["imgSrc"]
        slices.append(slice_)
    widget["texList"][0]["slices"] = slices
    widget["texList"][0]["currentSliceIdx"] = 0


def static_slide(template: dict, *, widget_id: str, name: str, filename: str,
                 dest_name: str, left: int, top: int, width: int, height: int,
                 w_id: int, abs_left: int, abs_top: int, project: Path) -> dict:
    widget = copy.deepcopy(template)
    widget["id"] = widget_id
    widget["name"] = name
    widget["tag"] = ""
    widget["wId"] = w_id
    widget["zIndex"] = 3
    info = widget["info"]
    info["left"] = left
    info["top"] = top
    info["width"] = width
    info["height"] = height
    info["absoluteLeft"] = abs_left
    info["absoluteTop"] = abs_top
    copy_icon(ICON_DIR / filename, project / dest_name, (width, height))
    slice_ = copy.deepcopy(widget["texList"][0]["slices"][0])
    slice_["imgName"] = name
    slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
    slice_["originSrc"] = slice_["imgSrc"]
    widget["texList"][0]["slices"] = [slice_]
    widget["texList"][0]["currentSliceIdx"] = 0
    return widget


def place_text(template: dict, *, widget_id: str, name: str, tag: str, w_id: int,
               text: str, left: int, top: int, width: int, height: int,
               font_size: int, abs_left: int, abs_top: int,
               align: str = "left") -> dict:
    return clone_text(
        template,
        widget_id=widget_id,
        name=name,
        tag=tag,
        w_id=w_id,
        text=text,
        left=left,
        top=top,
        width=width,
        height=height,
        font_size=font_size,
        font_range="Portuguese",
        color=DARK,
        align=align,
        abs_left=abs_left,
        abs_top=abs_top,
    )


def rebuild_monitor(project: Path, data: dict) -> None:
    page = data["pageList"][2]
    page["name"] = "Monitor"
    page["backgroundColor"] = "rgb(236,242,248)"
    paint_page(project / "r-2-0.png")

    top = page["canvasList"][0]
    for widget in top["subCanvasList"][0]["widgetList"]:
        widget["info"]["fontColor"] = DARK
    # Remove the factory WhatsApp mark from the Monitor header.
    top["subCanvasList"][0]["widgetList"] = [
        widget
        for widget in top["subCanvasList"][0]["widgetList"]
        if widget.get("name") != "whatsapp_logo"
    ]

    text_template = page["canvasList"][1]["subCanvasList"][0]["widgetList"][1]
    slide_template = page["canvasList"][1]["subCanvasList"][0]["widgetList"][0]

    battery = copy.deepcopy(page["canvasList"][1])
    battery["x"] = 0
    battery["y"] = 36
    battery["w"] = 240
    battery["h"] = 52
    icon = copy.deepcopy(slide_template)
    icon["info"].update({
        "left": 16, "top": 4, "width": 73, "height": 40,
        "absoluteLeft": 16, "absoluteTop": 40,
    })
    slide_frames(icon, BATTERY_FRAMES, "r-2-1-bat", (73, 40), project)
    percent = copy.deepcopy(text_template)
    percent["id"] = "2.1.0.1"
    percent["name"] = "batteryPercente"
    percent["tag"] = "Battery_Percent"
    percent["wId"] = 2
    percent["info"].update({
        "text": "71%",
        "left": 100,
        "top": 8,
        "width": 124,
        "height": 40,
        "fontSize": 40,
        "fontRange": "battery",
        "fontColor": DARK,
        "align": "left",
        "absoluteLeft": 100,
        "absoluteTop": 42,
    })
    percent["originFont"] = {
        "src": "\\Inconsolata-40-bold-null-full-battery.png",
        "w": 40,
        "h": 40,
        "paddingX": 7,
        "paddingY": 7,
        "W": 54,
        "H": 54,
        "fontRange": "battery",
        "alphaType": 0,
        "paddingRatio": 1.3,
    }
    battery["subCanvasList"][0]["widgetList"] = [icon, percent]

    wifi = copy.deepcopy(page["canvasList"][2])
    wifi["x"] = 0
    wifi["y"] = 96
    wifi["w"] = 240
    wifi["h"] = 64
    wifi_icon = static_slide(
        slide_template,
        widget_id="2.2.0.0",
        name="wifi_icon",
        filename="sistema/wifi.png",
        dest_name="r-2-2-wifi.png",
        left=12,
        top=6,
        width=28,
        height=28,
        w_id=3,
        abs_left=12,
        abs_top=102,
        project=project,
    )
    wifi_icon["tag"] = "Wifi_Status"
    slide_frames(wifi_icon, WIFI_FRAMES, "r-2-2-wifi", (28, 28), project)
    wifi_name = place_text(
        text_template,
        widget_id="2.2.0.1",
        name="wifiName",
        tag="Wifi_SSID",
        w_id=4,
        text="Morais Wireless",
        left=46,
        top=10,
        width=182,
        height=22,
        font_size=15,
        abs_left=46,
        abs_top=106,
    )
    rx_icon = static_slide(
        slide_template,
        widget_id="2.2.0.2",
        name="rx_icon",
        filename="sistema/recebendo.png",
        dest_name="r-2-2-rx.png",
        left=46,
        top=36,
        width=22,
        height=22,
        w_id=5,
        abs_left=46,
        abs_top=132,
        project=project,
    )
    rx_text = place_text(
        text_template,
        widget_id="2.2.0.3",
        name="rxRate",
        tag="Net_Rx_Rate",
        w_id=6,
        text="1.2 MB/s",
        left=70,
        top=36,
        width=68,
        height=22,
        font_size=15,
        abs_left=70,
        abs_top=132,
    )
    tx_icon = static_slide(
        slide_template,
        widget_id="2.2.0.4",
        name="tx_icon",
        filename="sistema/enviando.png",
        dest_name="r-2-2-tx.png",
        left=140,
        top=36,
        width=22,
        height=22,
        w_id=7,
        abs_left=140,
        abs_top=132,
        project=project,
    )
    tx_text = place_text(
        text_template,
        widget_id="2.2.0.5",
        name="txRate",
        tag="Net_Tx_Rate",
        w_id=8,
        text="240 KB/s",
        left=164,
        top=36,
        width=68,
        height=22,
        font_size=15,
        abs_left=164,
        abs_top=132,
    )
    wifi["subCanvasList"][0]["widgetList"] = [
        wifi_icon, wifi_name, rx_icon, rx_text, tx_icon, tx_text,
    ]

    bluetooth = copy.deepcopy(page["canvasList"][3])
    bluetooth["x"] = 0
    bluetooth["y"] = 166
    bluetooth["w"] = 240
    bluetooth["h"] = 40
    bt_icon = static_slide(
        slide_template,
        widget_id="2.3.0.0",
        name="bt_icon",
        filename="sistema/bluetooth-desconectado.png",
        dest_name="r-2-3-bt.png",
        left=12,
        top=6,
        width=28,
        height=28,
        w_id=9,
        abs_left=12,
        abs_top=172,
        project=project,
    )
    bt_icon["tag"] = "BT_Status"
    slide_frames(bt_icon, BT_FRAMES, "r-2-3-bt", (28, 28), project)
    bt_name = place_text(
        text_template,
        widget_id="2.3.0.1",
        name="btName",
        tag="BT_Name",
        w_id=10,
        text="Desconectado",
        left=46,
        top=10,
        width=182,
        height=22,
        font_size=15,
        abs_left=46,
        abs_top=176,
    )
    bluetooth["subCanvasList"][0]["widgetList"] = [bt_icon, bt_name]
    page["canvasList"] = [top, battery, wifi, bluetooth]


def rebuild_system(project: Path, data: dict) -> None:
    page = data["pageList"][0]
    page["name"] = "Sistema"
    page["backgroundColor"] = "rgb(236,242,248)"
    paint_page(project / "r-0-0.png")

    monitor = data["pageList"][2]
    top = copy.deepcopy(monitor["canvasList"][0])
    top["id"] = "0.0"
    title = next(
        widget
        for widget in top["subCanvasList"][0]["widgetList"]
        if widget.get("name") == "Monitor"
    )
    title["name"] = "Sistema"
    title["info"]["text"] = "Sistema"
    slide_template = monitor["canvasList"][1]["subCanvasList"][0]["widgetList"][0]
    text_template = monitor["canvasList"][1]["subCanvasList"][0]["widgetList"][1]

    rows = copy.deepcopy(monitor["canvasList"][1])
    rows["id"] = "0.1"
    rows["name"] = "Sistema"
    rows["x"] = 0
    rows["y"] = 32
    rows["w"] = 240
    rows["h"] = 208

    widgets = []
    specs = [
        ("cpu", "sistema/cpu.png", "CPU", "CPU_Detail", "42%", 12, 42, 46, 36, 1140),
        ("ram", "sistema/ram.png", "RAM", "RAM_Detail", "61%", 12, 104, 46, 98, 1141),
        ("gpu", "sistema/gpu.png", "GPU", "GPU_Usage", "24%", 12, 166, 46, 160, 1125),
    ]
    w_id = 1
    for key, icon_name, label, tag, sample, icon_x, icon_y, text_x, text_y, _reg in specs:
        widgets.append(static_slide(
            slide_template,
            widget_id=f"0.1.0.{w_id}",
            name=f"{key}_icon",
            filename=icon_name,
            dest_name=f"r-0-1-{key}.png",
            left=icon_x,
            top=icon_y - 32,
            width=28,
            height=28,
            w_id=w_id,
            abs_left=icon_x,
            abs_top=icon_y,
            project=project,
        ))
        w_id += 1
        widgets.append(place_text(
            text_template,
            widget_id=f"0.1.0.{w_id}",
            name=f"{key}_label",
            tag="",
            w_id=w_id,
            text=label,
            left=text_x,
            top=text_y - 32,
            width=80,
            height=22,
            font_size=15,
            abs_left=text_x,
            abs_top=text_y,
        ))
        w_id += 1
        widgets.append(place_text(
            text_template,
            widget_id=f"0.1.0.{w_id}",
            name=f"{key}_value",
            tag=tag,
            w_id=w_id,
            text=sample,
            left=text_x,
            top=text_y - 14,
            width=80,
            height=28,
            font_size=22,
            abs_left=text_x,
            abs_top=text_y + 18,
        ))
        w_id += 1

    widgets.append(static_slide(
        slide_template,
        widget_id="0.1.0.20",
        name="cpu_temp_icon",
        filename="sistema/temperatura.png",
        dest_name="r-0-1-cpu-temp.png",
        left=132,
        top=18,
        width=22,
        height=22,
        w_id=20,
        abs_left=132,
        abs_top=50,
        project=project,
    ))
    widgets.append(place_text(
        text_template,
        widget_id="0.1.0.21",
        name="cpu_temp",
        tag="CPU_Temp",
        w_id=21,
        text="68°C",
        left=156,
        top=16,
        width=72,
        height=28,
        font_size=22,
        abs_left=156,
        abs_top=48,
    ))
    widgets.append(static_slide(
        slide_template,
        widget_id="0.1.0.22",
        name="gpu_temp_icon",
        filename="sistema/temperatura.png",
        dest_name="r-0-1-gpu-temp.png",
        left=132,
        top=142,
        width=22,
        height=22,
        w_id=22,
        abs_left=132,
        abs_top=174,
        project=project,
    ))
    widgets.append(place_text(
        text_template,
        widget_id="0.1.0.23",
        name="gpu_temp",
        tag="GPU_Temp",
        w_id=23,
        text="68°C",
        left=156,
        top=140,
        width=72,
        height=28,
        font_size=22,
        abs_left=156,
        abs_top=172,
    ))
    rows["subCanvasList"][0]["widgetList"] = widgets
    page["canvasList"] = [top, rows]


def ensure_runtime_tags(data: dict) -> None:
    template = next(
        tag for tag in data["tagList"] if tag.get("indexOfRegister") == 1082
    )
    for name, register in (
        ("Net_Rx_Rate", 1122),
        ("Net_Tx_Rate", 1123),
        ("GPU_Usage", 1125),
        ("CPU_Temp", 1126),
        ("GPU_Temp", 1127),
        ("CPU_Detail", 1140),
        ("RAM_Detail", 1141),
    ):
        ensure_tag(data["tagList"], template, name=name, register=register)


def main() -> None:
    if PROJECT.exists():
        shutil.rmtree(PROJECT)
    PROJECT.mkdir(parents=True)
    with zipfile.ZipFile(FACTORY_ZIP) as zin:
        zin.extractall(PROJECT)

    data = json.loads((PROJECT / "data.json").read_text(encoding="utf-8"))
    rebuild_climate(PROJECT, data)
    rebuild_monitor(PROJECT, data)
    rebuild_system(PROJECT, data)
    ensure_runtime_tags(data)
    shrink_gifs(PROJECT, data)
    (PROJECT / "data.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    write_zip(PROJECT, OUT_ZIP)


if __name__ == "__main__":
    main()
