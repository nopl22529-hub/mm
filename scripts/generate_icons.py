#!/usr/bin/env python3
"""Generate the MonTupe app icon and all platform sizes.

The icon is drawn programmatically (violet gradient + white play button)
so CI can regenerate every size without binary assets in git history.
Run from the repository root: python3 scripts/generate_icons.py
"""
import json
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent


def draw_icon(size: int) -> Image.Image:
    top = (38, 20, 92)      # deep indigo
    mid = (103, 58, 183)    # violet
    bot = (156, 39, 176)    # purple-magenta
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * size)
            if t < 0.5:
                k = t * 2
                c = tuple(int(top[i] + (mid[i] - top[i]) * k) for i in range(3))
            else:
                k = (t - 0.5) * 2
                c = tuple(int(mid[i] + (bot[i] - mid[i]) * k) for i in range(3))
            px[x, y] = c
    d = ImageDraw.Draw(img, "RGBA")
    cx = cy = size // 2
    r = int(size * 0.322)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 36))
    r2 = int(size * 0.293)
    d.ellipse(
        [cx - r2, cy - r2, cx + r2, cy + r2],
        outline=(255, 255, 255, 110),
        width=max(2, size // 100),
    )
    tri = [
        (cx - int(size * 0.127), cy - int(size * 0.186)),
        (cx - int(size * 0.127), cy + int(size * 0.186)),
        (cx + int(size * 0.205), cy),
    ]
    d.polygon(tri, fill=(255, 255, 255, 255))
    return img


def draw_notification(size: int) -> Image.Image:
    n = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    nd = ImageDraw.Draw(n)
    m = size * 0.22
    nd.polygon([(m, m), (m, size - m), (size - m * 0.8, size / 2)],
               fill=(255, 255, 255, 255))
    return n


def main() -> None:
    icon = draw_icon(1024)
    icon.save(ROOT / "assets/icon/icon.png")

    # Android launcher icons
    for folder, size in [
        ("mipmap-mdpi", 48),
        ("mipmap-hdpi", 72),
        ("mipmap-xhdpi", 96),
        ("mipmap-xxhdpi", 144),
        ("mipmap-xxxhdpi", 192),
    ]:
        icon.resize((size, size), Image.LANCZOS).save(
            ROOT / f"android/app/src/main/res/{folder}/launcher_icon.png"
        )

    # Android notification icons
    for folder, size in [
        ("drawable-mdpi", 24),
        ("drawable-hdpi", 36),
        ("drawable-xhdpi", 48),
        ("drawable-xxhdpi", 72),
        ("drawable-xxxhdpi", 96),
    ]:
        draw_notification(size).save(
            ROOT / f"android/app/src/main/res/{folder}/ic_notification.png"
        )

    # iOS app icon set (sizes from Contents.json)
    ios_dir = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    contents = json.loads((ios_dir / "Contents.json").read_text())
    for entry in contents["images"]:
        filename = entry.get("filename")
        if not filename:
            continue
        points = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].rstrip("x"))
        px = int(points * scale)
        icon.resize((px, px), Image.LANCZOS).save(ios_dir / filename)

    # Fastlane store icon
    icon.resize((512, 512), Image.LANCZOS).save(
        ROOT / "fastlane/metadata/android/en-US/images/icon.png"
    )
    print("MonTupe icons generated")


if __name__ == "__main__":
    main()
