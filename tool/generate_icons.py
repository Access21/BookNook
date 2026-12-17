"""Generates BookNook launcher icons (open book with a heart).

The adaptive icon (Android 8+) is a vector drawable in
android/app/src/main/res/drawable/ic_launcher_foreground.xml. This script
renders the same artwork to PNG for older launchers and for the README.

Run from the project root:  python3 tool/generate_icons.py
Requires: pip install cairocffi
"""

import math
import os

import cairocffi as cairo

SOFT_PINK = (0xF9, 0xDD, 0xE8)
PASTEL_PINK = (0xEA, 0xB5, 0xCD)
PRIMARY = (0xCF, 0x78, 0x9E)
PRIMARY_DARK = (0xAD, 0x52, 0x79)
BACKGROUND = (0xFF, 0xF5, 0xF8)
WHITE = (0xFF, 0xFF, 0xFF)

DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
RES = "android/app/src/main/res"


def rgb(ctx, color):
    ctx.set_source_rgb(*(c / 255 for c in color))


def quad(ctx, cx, cy, x, y):
    """Quadratic bezier from the current point, expressed as a cubic."""
    x0, y0 = ctx.get_current_point()
    ctx.curve_to(
        x0 + 2 / 3 * (cx - x0),
        y0 + 2 / 3 * (cy - y0),
        x + 2 / 3 * (cx - x),
        y + 2 / 3 * (cy - y),
        x,
        y,
    )


def draw_artwork(ctx):
    """Draws the artwork in the 108x108 adaptive-icon coordinate space."""
    ctx.save()
    ctx.translate(54, 54)
    ctx.scale(0.85, 0.85)
    ctx.translate(-54, -54)

    # Cover
    ctx.move_to(26, 52)
    ctx.line_to(26, 80)
    quad(ctx, 40, 74.5, 54, 80)
    quad(ctx, 68, 74.5, 82, 80)
    ctx.line_to(82, 52)
    quad(ctx, 68, 46.5, 54, 52)
    quad(ctx, 40, 46.5, 26, 52)
    ctx.close_path()
    rgb(ctx, PRIMARY)
    ctx.fill()

    # Left page
    ctx.move_to(29, 50)
    quad(ctx, 41.5, 44, 54, 50.5)
    ctx.line_to(54, 77)
    quad(ctx, 41.5, 71.5, 29, 77)
    ctx.close_path()
    rgb(ctx, WHITE)
    ctx.fill()

    # Right page
    ctx.move_to(54, 50.5)
    quad(ctx, 66.5, 44, 79, 50)
    ctx.line_to(79, 77)
    quad(ctx, 66.5, 71.5, 54, 77)
    ctx.close_path()
    rgb(ctx, BACKGROUND)
    ctx.fill()

    # Spine and page lines
    ctx.set_line_width(1.4)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    rgb(ctx, PASTEL_PINK)
    ctx.move_to(54, 50.5)
    ctx.line_to(54, 77)
    ctx.stroke()
    for y in (57, 62, 67):
        ctx.move_to(34, y)
        quad(ctx, 41.5, y - 3, 49, y)
        ctx.stroke()
        ctx.move_to(59, y)
        quad(ctx, 66.5, y - 3, 74, y)
        ctx.stroke()

    # Heart
    ctx.move_to(54, 44)
    ctx.curve_to(47, 39.5, 44, 36, 44, 32.5)
    ctx.curve_to(44, 29.6, 46.2, 27.5, 49, 27.5)
    ctx.curve_to(51.2, 27.5, 53, 28.8, 54, 30.6)
    ctx.curve_to(55, 28.8, 56.8, 27.5, 59, 27.5)
    ctx.curve_to(61.8, 27.5, 64, 29.6, 64, 32.5)
    ctx.curve_to(64, 36, 61, 39.5, 54, 44)
    ctx.close_path()
    rgb(ctx, PRIMARY_DARK)
    ctx.fill()
    ctx.restore()


def rounded_rect(ctx, size, radius):
    ctx.new_sub_path()
    ctx.arc(size - radius, radius, radius, -math.pi / 2, 0)
    ctx.arc(size - radius, size - radius, radius, 0, math.pi / 2)
    ctx.arc(radius, size - radius, radius, math.pi / 2, math.pi)
    ctx.arc(radius, radius, radius, math.pi, 3 * math.pi / 2)
    ctx.close_path()


def render(size, round_shape, path):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surface)
    if round_shape:
        ctx.arc(size / 2, size / 2, size / 2, 0, 2 * math.pi)
    else:
        rounded_rect(ctx, size, size * 0.22)
    rgb(ctx, SOFT_PINK)
    ctx.fill()
    # Map the central 72 units of the 108 canvas onto the whole icon.
    ctx.scale(size / 72, size / 72)
    ctx.translate(-18, -18)
    draw_artwork(ctx)
    surface.write_to_png(path)


def main():
    for density, size in DENSITIES.items():
        folder = os.path.join(RES, f"mipmap-{density}")
        os.makedirs(folder, exist_ok=True)
        render(size, False, os.path.join(folder, "ic_launcher.png"))
        render(size, True, os.path.join(folder, "ic_launcher_round.png"))
    os.makedirs("assets/icons", exist_ok=True)
    render(512, False, "assets/icons/app_icon.png")


if __name__ == "__main__":
    main()
