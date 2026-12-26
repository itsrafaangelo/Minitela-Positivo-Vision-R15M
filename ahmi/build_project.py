#!/usr/bin/env python3
"""Monta o file.zip da Minitela com os ícones atuais e as páginas desenhadas."""

from __future__ import annotations

import copy
import json
import os
import shutil
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

LANCZOS = getattr(getattr(Image, "Resampling", Image), "LANCZOS")

from build_climate import (
    ACCENT,
    DARK,
    FACTORY_ZIP,
    HEADER,
    LIGHT_BG,
    LINE,
    OUT_ZIP,
    PROJECT,
    clone_text,
    ensure_number_tag,
    ensure_tag,
    rebuild_climate,
    sync_gifs,
    write_zip,
)

ROOT = Path(__file__).resolve().parent
ICON_DIR = ROOT.parent / "assets" / "icons" / "png"
GIF_DIR = ROOT.parent / "assets" / "gifs"
RESOURCE_PREFIX = "/project/67004c7703ad6966e4fe0d13/resources"
MUTED = "rgba(107,94,82,1)"
GIF_SLOTS = (
    ("slot-1.gif", "1i1h1e37393671471.gif"),
    ("slot-2.gif", "1h1k1e37393671464.gif"),
    ("slot-3.gif", "1h1m1e37393671466.gif"),
)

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


def paint_page(path: Path, rules: tuple[int, ...] = ()) -> None:
    image = Image.new("RGBA", (240, 240), LIGHT_BG)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 239, 31), fill=HEADER)
    draw.rectangle((0, 0, 3, 31), fill=ACCENT)
    draw.line((8, 31, 231, 31), fill=LINE, width=1)
    for y in rules:
        draw.line((12, y, 227, y), fill=LINE, width=1)
    image.save(path)


def copy_icon(src: Path, dest: Path, size: tuple[int, int]) -> None:
    image = Image.open(src).convert("RGBA")
    if image.size != size:
        image = image.resize(size, LANCZOS)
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
    page["backgroundColor"] = "rgb(246,241,232)"
    paint_page(project / "r-2-0.png", rules=(92,))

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
    battery["y"] = 38
    battery["w"] = 240
    battery["h"] = 56
    icon = copy.deepcopy(slide_template)
    icon["info"].update({
        "left": 12, "top": 4, "width": 73, "height": 40,
        "absoluteLeft": 12, "absoluteTop": 42,
    })
    slide_frames(icon, BATTERY_FRAMES, "r-2-1-bat", (73, 40), project)
    percent = place_text(
        text_template,
        widget_id="2.1.0.1",
        name="batteryPercente",
        tag="Battery_Percent",
        w_id=2,
        text="71%",
        left=96,
        top=2,
        width=132,
        height=48,
        font_size=22,
        abs_left=96,
        abs_top=40,
    )
    # Inconsolata 40 no conjunto battery: dígitos e %. O espaçamento de
    # fábrica junta o padding interno do bitmap sem esmagar o "100%".
    percent["info"].update({
        "fontSize": 40,
        "fontRange": "battery",
        "spacing": 0,
        "halfSpacing": -18,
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
    wifi["y"] = 100
    wifi["w"] = 240
    wifi["h"] = 84
    wifi_icon = static_slide(
        slide_template,
        widget_id="2.2.0.0",
        name="wifi_icon",
        filename="sistema/wifi.png",
        dest_name="r-2-2-wifi.png",
        left=12,
        top=4,
        width=28,
        height=28,
        w_id=3,
        abs_left=12,
        abs_top=104,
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
        left=48,
        top=8,
        width=180,
        height=22,
        font_size=15,
        abs_left=48,
        abs_top=108,
    )
    rx_icon = static_slide(
        slide_template,
        widget_id="2.2.0.2",
        name="rx_icon",
        filename="sistema/recebendo.png",
        dest_name="r-2-2-rx.png",
        left=48,
        top=32,
        width=22,
        height=22,
        w_id=5,
        abs_left=48,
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
        left=74,
        top=32,
        width=154,
        height=22,
        font_size=15,
        abs_left=74,
        abs_top=132,
    )
    tx_icon = static_slide(
        slide_template,
        widget_id="2.2.0.4",
        name="tx_icon",
        filename="sistema/enviando.png",
        dest_name="r-2-2-tx.png",
        left=48,
        top=56,
        width=22,
        height=22,
        w_id=7,
        abs_left=48,
        abs_top=156,
        project=project,
    )
    tx_text = place_text(
        text_template,
        widget_id="2.2.0.5",
        name="txRate",
        tag="Net_Tx_Rate",
        w_id=8,
        text="240 KB/s",
        left=74,
        top=56,
        width=154,
        height=22,
        font_size=15,
        abs_left=74,
        abs_top=156,
    )
    wifi["subCanvasList"][0]["widgetList"] = [
        wifi_icon, wifi_name, rx_icon, rx_text, tx_icon, tx_text,
    ]

    bluetooth = copy.deepcopy(page["canvasList"][3])
    bluetooth["x"] = 0
    bluetooth["y"] = 186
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
        abs_top=192,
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
        left=48,
        top=10,
        width=180,
        height=22,
        font_size=15,
        abs_left=48,
        abs_top=196,
    )
    bluetooth["subCanvasList"][0]["widgetList"] = [bt_icon, bt_name]
    page["canvasList"] = [top, battery, wifi, bluetooth]


def rebuild_system(project: Path, data: dict) -> None:
    page = data["pageList"][0]
    page["name"] = "Sistema"
    page["backgroundColor"] = "rgb(246,241,232)"
    paint_page(project / "r-0-0.png", rules=(92, 156))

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
    title["info"]["width"] = 110
    title["info"]["fontRange"] = "Portuguese"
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
        ("cpu", "sistema/cpu.png", "CPU", "CPU_Detail", "42%", 12, 46, 48, 40, 1140),
        ("ram", "sistema/ram.png", "RAM", "RAM_Detail", "61%", 12, 110, 48, 104, 1141),
        ("gpu", "sistema/gpu.png", "GPU", "GPU_Usage", "24%", 12, 174, 48, 168, 1125),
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
        label_widget = place_text(
            text_template,
            widget_id=f"0.1.0.{w_id}",
            name=f"{key}_label",
            tag=f"{label}_Label",
            w_id=w_id,
            text=label,
            left=text_x,
            top=text_y - 32,
            width=80,
            height=18,
            font_size=15,
            abs_left=text_x,
            abs_top=text_y,
        )
        label_widget["info"]["fontColor"] = MUTED
        widgets.append(label_widget)
        w_id += 1
        widgets.append(place_text(
            text_template,
            widget_id=f"0.1.0.{w_id}",
            name=f"{key}_value",
            tag=tag,
            w_id=w_id,
            text=sample,
            left=text_x,
            top=text_y - 16,
            width=80,
            height=26,
            font_size=22,
            abs_left=text_x,
            abs_top=text_y + 16,
        ))
        w_id += 1

    ram_amount = place_text(
        text_template,
        widget_id="0.1.0.24",
        name="ram_amount",
        tag="RAM_Amount",
        w_id=24,
        text="9.4 / 15.4 GB",
        left=86,
        top=72,
        width=142,
        height=18,
        font_size=15,
        abs_left=86,
        abs_top=104,
        align="right",
    )
    ram_amount["info"]["fontColor"] = MUTED
    widgets.append(ram_amount)

    widgets.append(static_slide(
        slide_template,
        widget_id="0.1.0.20",
        name="cpu_temp_icon",
        filename="sistema/temperatura.png",
        dest_name="r-0-1-cpu-temp.png",
        left=136,
        top=22,
        width=22,
        height=22,
        w_id=20,
        abs_left=136,
        abs_top=54,
        project=project,
    ))
    widgets.append(place_text(
        text_template,
        widget_id="0.1.0.21",
        name="cpu_temp",
        tag="CPU_Temp",
        w_id=21,
        text="68°C",
        left=160,
        top=18,
        width=68,
        height=26,
        font_size=22,
        abs_left=160,
        abs_top=50,
    ))
    widgets.append(static_slide(
        slide_template,
        widget_id="0.1.0.22",
        name="gpu_temp_icon",
        filename="sistema/temperatura.png",
        dest_name="r-0-1-gpu-temp.png",
        left=136,
        top=150,
        width=22,
        height=22,
        w_id=22,
        abs_left=136,
        abs_top=182,
        project=project,
    ))
    widgets.append(place_text(
        text_template,
        widget_id="0.1.0.23",
        name="gpu_temp",
        tag="GPU_Temp",
        w_id=23,
        text="68°C",
        left=160,
        top=146,
        width=68,
        height=26,
        font_size=22,
        abs_left=160,
        abs_top=178,
    ))
    rows["subCanvasList"][0]["widgetList"] = widgets
    page["canvasList"] = [top, rows]


def rebuild_notes(project: Path, data: dict) -> None:
    page = data["pageList"][1]
    page["name"] = "Notas"
    page["backgroundColor"] = "rgb(246,241,232)"
    paint_page(project / "r-1-0.png")

    top = page["canvasList"][0]
    top["x"] = 0
    top["y"] = 0
    top["w"] = 240
    top["h"] = 32
    widgets = [
        widget
        for widget in top["subCanvasList"][0]["widgetList"]
        if widget.get("name") != "whatsapp_logo"
    ]
    for widget in widgets:
        widget["info"]["fontColor"] = DARK
        if widget.get("name") == "Notas":
            widget["info"].update({
                "left": 12,
                "top": 6,
                "width": 80,
                "height": 20,
                "absoluteLeft": 12,
                "absoluteTop": 6,
            })
        elif widget.get("tag") == "dateHour":
            widget["info"].update({
                "left": 108,
                "top": 7,
                "width": 120,
                "height": 18,
                "absoluteLeft": 108,
                "absoluteTop": 7,
                "align": "right",
            })
    top["subCanvasList"][0]["widgetList"] = widgets

    body = page["canvasList"][1]
    body["x"] = 0
    body["y"] = 40
    body["w"] = 240
    body["h"] = 200
    note = body["subCanvasList"][0]["widgetList"][0]
    note["info"].update({
        "text": "Comprar café e pão.",
        "left": 12,
        "top": 8,
        "width": 216,
        "height": 176,
        "fontSize": 22,
        "fontColor": DARK,
        "absoluteLeft": 12,
        "absoluteTop": 48,
    })
    page["canvasList"] = [top, body]


def title_font_candidates() -> list[Path]:
    windir = Path(os.environ.get("WINDIR", r"C:\Windows"))
    configured = os.environ.get("MINITELA_TITLE_FONT")
    candidates = [
        Path("/usr/share/fonts/liberation-mono-fonts/LiberationMono-Bold.ttf"),
        Path("/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf"),
        Path("/usr/share/fonts/liberation/LiberationMono-Bold.ttf"),
        windir / "Fonts" / "consolab.ttf",
        windir / "Fonts" / "courbd.ttf",
        windir / "Fonts" / "lucon.ttf",
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"),
        Path("/usr/share/fonts/dejavu-sans-mono-fonts/DejaVuSansMono-Bold.ttf"),
    ]
    if configured:
        candidates.insert(0, Path(configured))
    return candidates


def resolve_title_font() -> Path:
    for candidate in title_font_candidates():
        if candidate.is_file():
            return candidate
    searched = ", ".join(str(path) for path in title_font_candidates())
    raise FileNotFoundError(
        "Nenhuma fonte monoespaçada em negrito foi encontrada para o título. "
        f"Caminhos tentados: {searched}"
    )


def render_title_image(text: str, dest: Path, width: int) -> None:
    image = Image.new("RGBA", (width, 20), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype(str(resolve_title_font()), 16)
    draw.text((0, 1), text, font=font, fill=(0, 0, 0, 255))
    image.save(dest)


def bind_title_image(project: Path, widget: dict, text: str, dest_name: str,
                     width: int) -> None:
    render_title_image(text, project / dest_name, width)
    widget["name"] = text
    info = widget["info"]
    info["text"] = text
    info["width"] = width
    info["height"] = 20
    info["align"] = "left"
    info["originX"] = "left"
    info["originY"] = "top"
    info["fontColor"] = "rgba(0,0,0,1)"
    info["left"] = 12
    info["absoluteLeft"] = 12
    slice_ = widget["texList"][0]["slices"][0]
    slice_["imgName"] = text
    slice_["imgSrc"] = f"{RESOURCE_PREFIX}/{dest_name}"
    slice_["originSrc"] = slice_["imgSrc"]
    # MyAlphaSlide pinta as letras com a cor do segundo conjunto, "底色".
    # Notas já vinha preta de fábrica; Sistema, Monitor e Clima vinham brancas.
    if len(widget.get("texList") or []) > 1:
        fill = widget["texList"][1].get("slices") or []
        if fill:
            fill[0]["color"] = "rgba(0,0,0,1)"


def align_header(page: dict, title_name: str) -> None:
    top = page["canvasList"][0]
    top["x"] = 0
    top["y"] = 0
    top["w"] = 240
    top["h"] = 32
    widgets = [
        widget
        for widget in top["subCanvasList"][0]["widgetList"]
        if widget.get("name") != "whatsapp_logo"
    ]
    for widget in widgets:
        info = widget["info"]
        if widget.get("tag") == "dateHour":
            info.update({
                "left": 108,
                "top": 7,
                "width": 124,
                "height": 18,
                "fontSize": 15,
                "fontRange": "Portuguese",
                "align": "right",
                "absoluteLeft": 108,
                "absoluteTop": 7,
            })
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
        elif widget.get("name") == title_name:
            info.update({
                "left": 12,
                "top": 6,
                "height": 20,
                "absoluteLeft": 12,
                "absoluteTop": 6,
            })
    top["subCanvasList"][0]["widgetList"] = widgets


def apply_gif_slots(project: Path) -> None:
    """Copia os GIFs do usuário. Sem essa pasta, o projeto fica com os GIFs de fábrica."""
    gif_dir = os.environ.get("MINITELA_GIF_DIR")
    if not gif_dir:
        return
    root = Path(gif_dir)
    for slot_name, factory_name in GIF_SLOTS:
        source = root / slot_name
        if source.exists():
            shutil.copy2(source, project / factory_name)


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
        ("CPU_Label", 1142),
        ("RAM_Label", 1143),
        ("GPU_Label", 1144),
        ("RAM_Amount", 1145),
        ("Weather_City_1", 1147),
        ("Weather_City_2", 1148),
        ("Weather_Temp_Wrap", 1149),
        ("Weather_Humidity_Wrap", 1151),
        ("Weather_Feels_Wrap", 1152),
        ("Weather_Min_Wrap", 1153),
        ("Weather_Max_Wrap", 1154),
        ("Weather_Sunrise_Wrap", 1155),
        ("Weather_Sunset_Wrap", 1156),
    ):
        ensure_tag(data["tagList"], template, name=name, register=register)
    ensure_number_tag(data["tagList"], template, name="Climate_Wrap", register=1146)
    ensure_number_tag(data["tagList"], template, name="Wifi_Quality", register=1084)
    ensure_number_tag(data["tagList"], template, name="BT_Status", register=1086)
    ensure_number_tag(data["tagList"], template, name="Wifi_Status", register=1087)
    ensure_number_tag(
        data["tagList"],
        template,
        name="Firmware_Version",
        register=1157,
        init=firmware_version(),
        store=True,
    )


def firmware_version() -> int:
    path = Path(__file__).resolve().parents[1] / "assets" / "acf" / "firmware.version"
    if path.exists():
        text = path.read_text(encoding="utf-8").strip()
        if text.isdigit():
            return max(1, int(text))
    return 1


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
    rebuild_notes(PROJECT, data)
    for page_index, name, dest_name, width in (
        (0, "Sistema", "r-0-0-sistema.png", 110),
        (1, "Notas", "r-1-0-notas.png", 80),
        (2, "Monitor", "r-2-0-monitor.png", 110),
        (3, "Clima", "r-3-0-clima.png", 90),
    ):
        title = next(
            widget
            for widget in data["pageList"][page_index]["canvasList"][0]["subCanvasList"][0]["widgetList"]
            if widget.get("name") == name
        )
        bind_title_image(PROJECT, title, name, dest_name, width)
        align_header(data["pageList"][page_index], name)
    apply_gif_slots(PROJECT)
    ensure_runtime_tags(data)
    sync_gifs(PROJECT, data)
    (PROJECT / "data.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    write_zip(PROJECT, OUT_ZIP)


if __name__ == "__main__":
    main()
