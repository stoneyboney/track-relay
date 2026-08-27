#!/usr/bin/env python3
"""Write a 1024x1024 AppIcon.png for the asset catalog.

Diagonal ocean -> hibiscus gradient background (the app's two runners), with
a hibiscus bloom on top: pointed vesica-shaped petals and a soft drop shadow
for depth. No external dependencies -- pure stdlib, matching the project's
"no extra install step" build.
"""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

ICON_DIR = Path(__file__).resolve().parents[1] / "TrackRelayPlanner" / "Assets.xcassets" / "AppIcon.appiconset"
ICON_PATH = ICON_DIR / "AppIcon.png"

SIZE = 1024
SUPERSAMPLE = 2  # 2x2 samples per pixel for antialiased edges

# Theme.swift palette
OCEAN = (0x3A, 0xA6, 0xC2)
HIBISCUS = (0xE8, 0x5A, 0x7A)
SAND = (0xFD, 0xF5, 0xE8)
SUN = (0xF5, 0xB3, 0x42)
INK = (0x1A, 0x3A, 0x47)

# Hibiscus geometry lives in the same 64-unit space as HibiscusFlower.swift's
# viewBox (32,32 = flower center). Petals are lens/vesica shapes -- the
# intersection of two circles -- which naturally taper to a point at both
# the outer tip and the inner base, unlike a plain ellipse.
PETAL_RX = 11.0  # half-width at the petal's widest point
PETAL_RY = 16.0  # half-length, flower-center to petal tip
PETAL_OFFSET_Y = -12.0  # midpoint of the petal's long axis, from center
PETAL_ANGLES = [math.radians(a) for a in (0, 72, 144, 216, 288)]

# A lens/vesica formed by two circles of radius R, centers offset by +-D
# *along X*, has its cusps (points) on the Y axis at +-sqrt(R^2-D^2) and its
# rounded widest point on the X axis at +-(R-D). So to get a petal that's
# pointed at the tip and base (along Y, the petal's long axis) and rounded at
# its widest (along X), PETAL_RY is the cusp distance and PETAL_RX is the
# rounded half-width -- the circle centers go on X, not Y.
_PETAL_CIRCLE_D = (PETAL_RY**2 - PETAL_RX**2) / (2 * PETAL_RX)
_PETAL_CIRCLE_R = PETAL_RX + _PETAL_CIRCLE_D

CENTER_R = 6.0
DOT_R = 2.5

SHADOW_OFFSET_PX = 16.0
SHADOW_ALPHA = 0.22


def lerp(a: int, b: int, t: float) -> float:
    return a + (b - a) * t


def blend(base: tuple[float, float, float], over: tuple[int, int, int], alpha: float) -> tuple[float, float, float]:
    return tuple(base[i] * (1 - alpha) + over[i] * alpha for i in range(3))


def background_color(x: float, y: float) -> tuple[float, float, float]:
    t = (x + y) / (2 * SIZE)
    return tuple(lerp(OCEAN[i], HIBISCUS[i], t) for i in range(3))


def rotate(dx: float, dy: float, angle: float) -> tuple[float, float]:
    """Rotates a point by -angle, i.e. transforms it into the local frame of
    a shape that was itself rotated by +angle around the origin."""
    cos_a, sin_a = math.cos(angle), math.sin(angle)
    return dx * cos_a + dy * sin_a, -dx * sin_a + dy * cos_a


def flower_color(dx: float, dy: float, scale: float) -> tuple[int, int, int] | None:
    """Returns the flower's color at an offset from icon center, or None if
    the point falls outside the flower (background/shadow shows through)."""
    if dx * dx + dy * dy <= (DOT_R * scale) ** 2:
        return INK
    if dx * dx + dy * dy <= (CENTER_R * scale) ** 2:
        return SUN

    petal_r2 = (_PETAL_CIRCLE_R * scale) ** 2
    petal_d = _PETAL_CIRCLE_D * scale
    for angle in PETAL_ANGLES:
        rx, ry = rotate(dx, dy, angle)
        ry -= PETAL_OFFSET_Y * scale
        c1 = (rx - petal_d) ** 2 + ry * ry <= petal_r2
        c2 = (rx + petal_d) ** 2 + ry * ry <= petal_r2
        if c1 and c2:
            return SAND

    return None


def render() -> bytes:
    scale = SIZE / 64
    cx = cy = SIZE / 2
    ss = SUPERSAMPLE
    inv_ss2 = 1.0 / (ss * ss)

    rows = []
    for y in range(SIZE):
        row = bytearray([0])  # PNG filter byte: none
        for x in range(SIZE):
            r = g = b = 0.0
            for sy in range(ss):
                py = y + (sy + 0.5) / ss
                dy = py - cy
                for sx in range(ss):
                    px = x + (sx + 0.5) / ss
                    dx = px - cx

                    color = background_color(px, py)
                    if flower_color(dx - SHADOW_OFFSET_PX, dy - SHADOW_OFFSET_PX, scale) is not None:
                        color = blend(color, INK, SHADOW_ALPHA)
                    flower = flower_color(dx, dy, scale)
                    if flower is not None:
                        color = flower

                    r += color[0]
                    g += color[1]
                    b += color[2]
            row += bytes((round(r * inv_ss2), round(g * inv_ss2), round(b * inv_ss2)))
        rows.append(bytes(row))
    return b"".join(rows)


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    chunk = chunk_type + data
    crc = zlib.crc32(chunk) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", crc)


def write_png(path: Path, width: int, height: int, raw: bytes) -> None:
    compressed = zlib.compress(raw, 9)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n"
    data += png_chunk(b"IHDR", ihdr)
    data += png_chunk(b"IDAT", compressed)
    data += png_chunk(b"IEND", b"")
    path.write_bytes(data)


def main() -> None:
    ICON_DIR.mkdir(parents=True, exist_ok=True)
    raw = render()
    write_png(ICON_PATH, SIZE, SIZE, raw)
    (ICON_DIR / "Contents.json").write_text(
        """{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "macos",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
""",
        encoding="utf-8",
    )
    print(f"Wrote {ICON_PATH}")


if __name__ == "__main__":
    main()
