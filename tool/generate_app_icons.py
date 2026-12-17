"""Generate platform app icons from assets/icon/app_icon.svg.

The artwork is "Purple and Gold Book Template" by @Falco276 (Openclipart
#300890), released under CC0 1.0 Public Domain Dedication.

Rasterisation uses headless Microsoft Edge, so this script targets Windows
development machines. Run it from the repository root:

    python tool/generate_app_icons.py
"""

from __future__ import annotations

import os
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCE_SVG = ROOT / "assets" / "icon" / "app_icon.svg"
MASTER_PNG = ROOT / "assets" / "icon" / "app_icon.png"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"
IOS_ICONS = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
WINDOWS_ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"

CANVAS = 1024
BOOK_HEIGHT_RATIO = 0.70
CORNER_RADIUS_RATIO = 0.18
RENDER_SCALE = 3
SVG_WIDTH = 524
SVG_HEIGHT = 835

# Light lavender gradient, tuned to the app's purple seed colour (#5B4A8A).
GRADIENT_TOP_LEFT = (0xF9, 0xF6, 0xFE)
GRADIENT_TOP_RIGHT = (0xEF, 0xE7, 0xFB)
GRADIENT_BOTTOM_LEFT = (0xE7, 0xDC, 0xF6)
GRADIENT_BOTTOM_RIGHT = (0xD9, 0xCB, 0xEF)

ANDROID_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

IOS_FILES = {
    "Icon-App-20x20@1x.png": 20,
    "Icon-App-20x20@2x.png": 40,
    "Icon-App-20x20@3x.png": 60,
    "Icon-App-29x29@1x.png": 29,
    "Icon-App-29x29@2x.png": 58,
    "Icon-App-29x29@3x.png": 87,
    "Icon-App-40x40@1x.png": 40,
    "Icon-App-40x40@2x.png": 80,
    "Icon-App-40x40@3x.png": 120,
    "Icon-App-60x60@2x.png": 120,
    "Icon-App-60x60@3x.png": 180,
    "Icon-App-76x76@1x.png": 76,
    "Icon-App-76x76@2x.png": 152,
    "Icon-App-83.5x83.5@2x.png": 167,
    "Icon-App-1024x1024@1x.png": 1024,
}

WINDOWS_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def find_edge() -> Path:
    candidates = [
        Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"))
        / "Microsoft" / "Edge" / "Application" / "msedge.exe",
        Path(os.environ.get("ProgramFiles", r"C:\Program Files"))
        / "Microsoft" / "Edge" / "Application" / "msedge.exe",
        Path(os.environ.get("LOCALAPPDATA", ""))
        / "Microsoft" / "Edge" / "Application" / "msedge.exe",
    ]
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    raise SystemExit("Microsoft Edge not found; it is required for SVG rasterisation.")


def render_svg(svg_path: Path, width: int, height: int, png_path: Path) -> None:
    """Rasterise an SVG file with a transparent background using headless Edge."""
    render_svg = png_path.with_suffix(".svg")
    markup = svg_path.read_text(encoding="utf-8")
    markup = markup.replace(
        f'width="{SVG_WIDTH}" height="{SVG_HEIGHT}"',
        f'width="{width}" height="{height}"',
        1,
    )
    render_svg.write_text(markup, encoding="utf-8")
    try:
        subprocess.run(
            [
                str(find_edge()),
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                "--force-device-scale-factor=1",
                "--default-background-color=00000000",
                f"--window-size={width},{height}",
                f"--screenshot={png_path}",
                render_svg.as_uri(),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        render_svg.unlink(missing_ok=True)


def crop_book(render: Image.Image) -> Image.Image:
    """Trim the render to the book artwork, dropping the scroll beneath it."""
    alpha = render.getchannel("A")
    width, height = render.size
    rows_with_content = [
        y for y in range(height) if alpha.crop((0, y, width, y + 1)).getbbox()
    ]
    if not rows_with_content:
        raise SystemExit("Rendered SVG is empty.")
    # The scroll sits below a full-width transparent gap; keep everything above it.
    end_row = rows_with_content[-1]
    for previous, current in zip(rows_with_content, rows_with_content[1:]):
        if current > previous + 1:
            end_row = previous
            break
    book = render.crop((0, 0, width, end_row + 1))
    bbox = book.getchannel("A").getbbox()
    return book.crop(bbox) if bbox else book


def make_background(size: int) -> Image.Image:
    corners = Image.new("RGB", (2, 2))
    corners.putpixel((0, 0), GRADIENT_TOP_LEFT)
    corners.putpixel((1, 0), GRADIENT_TOP_RIGHT)
    corners.putpixel((0, 1), GRADIENT_BOTTOM_LEFT)
    corners.putpixel((1, 1), GRADIENT_BOTTOM_RIGHT)
    return corners.resize((size, size), Image.Resampling.BICUBIC)


def compose_master(book: Image.Image) -> Image.Image:
    master = make_background(CANVAS).convert("RGBA")
    target_height = round(CANVAS * BOOK_HEIGHT_RATIO)
    target_width = round(book.width * target_height / book.height)
    scaled = book.resize((target_width, target_height), Image.Resampling.LANCZOS)
    offset = ((CANVAS - target_width) // 2, (CANVAS - target_height) // 2)
    master.alpha_composite(scaled, offset)
    return master


def add_rounded_corners(image: Image.Image) -> Image.Image:
    radius = round(image.width * CORNER_RADIUS_RATIO)
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, image.width - 1, image.height - 1), radius=radius, fill=255
    )
    rounded = image.copy()
    rounded.putalpha(mask)
    return rounded


def save_resized(image: Image.Image, size: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.Resampling.LANCZOS)
    resized.save(path, optimize=True)


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        render_png = Path(tmp) / "render.png"
        render_svg(
            SOURCE_SVG,
            SVG_WIDTH * RENDER_SCALE,
            SVG_HEIGHT * RENDER_SCALE,
            render_png,
        )
        with Image.open(render_png) as render:
            book = crop_book(render.convert("RGBA"))

    master = compose_master(book)
    MASTER_PNG.parent.mkdir(parents=True, exist_ok=True)
    # Drop the alpha channel: the App Store rejects icons that carry transparency.
    opaque = master.convert("RGB")
    opaque.save(MASTER_PNG, optimize=True)

    # Opaque, full-bleed square icons: Android legacy launcher and iOS.
    for folder, size in ANDROID_SIZES.items():
        save_resized(opaque, size, ANDROID_RES / folder / "ic_launcher.png")
    for filename, size in IOS_FILES.items():
        save_resized(opaque, size, IOS_ICONS / filename)

    # Rounded icon with transparent corners for the Windows taskbar/explorer.
    rounded = add_rounded_corners(master)
    WINDOWS_ICO.parent.mkdir(parents=True, exist_ok=True)
    rounded.save(WINDOWS_ICO, format="ICO", sizes=WINDOWS_SIZES)

    print(f"Master icon: {MASTER_PNG}")
    print(f"Android icons: {len(ANDROID_SIZES)}")
    print(f"iOS icons: {len(IOS_FILES)}")
    print(f"Windows icon: {WINDOWS_ICO}")


if __name__ == "__main__":
    main()

