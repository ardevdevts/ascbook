"""Generate platform app icons and splash assets from assets/icon/app_icon.png.

The master PNG is a full-bleed 1024px square. Run this from the repository
root after replacing it:

    python tool/generate_app_icons.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
MASTER_PNG = ROOT / "assets" / "icon" / "app_icon.png"
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"
IOS_ICONS = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
IOS_LAUNCH_IMAGES = ROOT / "ios" / "Runner" / "Assets.xcassets" / "LaunchImage.imageset"
WINDOWS_ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
SPLASH_MARK_ASSET = ROOT / "assets" / "icon" / "splash_mark.png"

CANVAS = 1024
CORNER_RADIUS_RATIO = 0.18

ANDROID_SPLASH_SIZES = {
    "drawable-mdpi": 96,
    "drawable-hdpi": 144,
    "drawable-xhdpi": 192,
    "drawable-xxhdpi": 288,
    "drawable-xxxhdpi": 384,
}

IOS_LAUNCH_FILES = {
    "LaunchImage.png": 96,
    "LaunchImage@2x.png": 192,
    "LaunchImage@3x.png": 288,
}

FLUTTER_SPLASH_MARK_SIZE = 384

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

WINDOWS_SIZES = [
    (16, 16),
    (24, 24),
    (32, 32),
    (48, 48),
    (64, 64),
    (128, 128),
    (256, 256),
]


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


def save_splash_mark(master: Image.Image, size: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = master.resize((size, size), Image.Resampling.LANCZOS).convert("RGBA")
    scale = 4
    mask = Image.new("L", (size * scale, size * scale), 0)
    radius = round(size * scale * CORNER_RADIUS_RATIO)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * scale - 1, size * scale - 1), radius=radius, fill=255
    )
    mask = mask.resize((size, size), Image.Resampling.LANCZOS)
    resized.putalpha(mask)
    resized.save(path, optimize=True)


def main() -> None:
    with Image.open(MASTER_PNG) as source:
        master = source.convert("RGB")
    if master.size != (CANVAS, CANVAS):
        master = master.resize((CANVAS, CANVAS), Image.Resampling.LANCZOS)
        # Drop the alpha channel: the App Store rejects icons that carry transparency.
        master.save(MASTER_PNG, optimize=True)

    # Opaque, full-bleed square icons: Android legacy launcher and iOS.
    for folder, size in ANDROID_SIZES.items():
        save_resized(master, size, ANDROID_RES / folder / "ic_launcher.png")
    for filename, size in IOS_FILES.items():
        save_resized(master, size, IOS_ICONS / filename)

    # Rounded icon with transparent corners for the Windows taskbar/explorer.
    rounded = add_rounded_corners(master.convert("RGBA"))
    WINDOWS_ICO.parent.mkdir(parents=True, exist_ok=True)
    rounded.save(WINDOWS_ICO, format="ICO", sizes=WINDOWS_SIZES)

    # Rounded mark with transparent corners for the native launch screens and
    # the Flutter startup loader.
    for folder, size in ANDROID_SPLASH_SIZES.items():
        save_splash_mark(master, size, ANDROID_RES / folder / "splash_icon.png")
    for filename, size in IOS_LAUNCH_FILES.items():
        save_splash_mark(master, size, IOS_LAUNCH_IMAGES / filename)
    save_splash_mark(master, FLUTTER_SPLASH_MARK_SIZE, SPLASH_MARK_ASSET)

    print(f"Master icon: {MASTER_PNG}")
    print(f"Android icons: {len(ANDROID_SIZES)}")
    print(f"iOS icons: {len(IOS_FILES)}")
    print(f"Windows icon: {WINDOWS_ICO}")
    print(f"Android splash icons: {len(ANDROID_SPLASH_SIZES)}")
    print(f"iOS launch images: {len(IOS_LAUNCH_FILES)}")
    print(f"Flutter splash mark: {SPLASH_MARK_ASSET}")


if __name__ == "__main__":
    main()
