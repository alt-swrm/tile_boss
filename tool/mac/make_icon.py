#!/usr/bin/env python3
"""Generates the macOS app icon (AppIcon.appiconset) from the tile mark.

Same mark as lib/core/widgets/tile_logo.dart and the Linux SVG
(app/linux/packaging/dev.tileboss.tile_boss.svg): one picture split into a
tall tile and two short ones. macOS icons sit on a rounded-square plate with
a soft shadow (Apple's grid: 824 px plate on a 1024 px canvas), so the mark is
drawn on a light plate. Needs pycairo and Pillow. Run from the repository root:
    python3 tool/mac/make_icon.py
"""
import io
import math
from pathlib import Path

import cairo
from PIL import Image, ImageFilter

OUT = Path("app/macos/Runner/Assets.xcassets/AppIcon.appiconset")
SIZE = 1024
PLATE, PLATE_R = 824, 185.4  # Apple macOS icon grid
STOPS = [(0, "#5FC9A8"), (0.5, "#5B7BE0"), (1, "#E88A9A")]
MARK = 520  # px the mark's 100-unit box covers
TILES = [(0, 0, 42, 100), (51, 0, 49, 45.5), (51, 54.5, 49, 45.5)]
TILE_R = 12


def rgb(hex_):
    return tuple(int(hex_[i : i + 2], 16) / 255 for i in (1, 3, 5))


def rounded_rect(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()


def surface_to_image(surface):
    buf = io.BytesIO()
    surface.write_to_png(buf)
    return Image.open(io.BytesIO(buf.getvalue())).convert("RGBA")


def draw():
    off = (SIZE - PLATE) / 2

    # Shadow: the plate's silhouette, blurred and shifted down a little.
    shadow = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
    ctx = cairo.Context(shadow)
    rounded_rect(ctx, off, off + 10, PLATE, PLATE, PLATE_R)
    ctx.set_source_rgba(0, 0, 0, 0.28)
    ctx.fill()
    image = surface_to_image(shadow).filter(ImageFilter.GaussianBlur(14))

    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
    ctx = cairo.Context(s)
    plate = cairo.LinearGradient(0, off, 0, off + PLATE)
    plate.add_color_stop_rgb(0, *rgb("#FFFFFF"))
    plate.add_color_stop_rgb(1, *rgb("#E9EDF6"))
    rounded_rect(ctx, off, off, PLATE, PLATE, PLATE_R)
    ctx.set_source(plate)
    ctx.fill()

    k = MARK / 100
    m = (SIZE - MARK) / 2
    grad = cairo.LinearGradient(m, m, m + MARK, m + MARK)
    for t, c in STOPS:
        grad.add_color_stop_rgb(t, *rgb(c))
    for x, y, w, h in TILES:
        rounded_rect(ctx, m + x * k, m + y * k, w * k, h * k, TILE_R * k)
    ctx.set_source(grad)
    ctx.fill()

    image.alpha_composite(surface_to_image(s))
    return image


def main():
    icon = draw()
    for px in (16, 32, 64, 128, 256, 512, 1024):
        icon.resize((px, px), Image.LANCZOS).save(OUT / f"app_icon_{px}.png")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
