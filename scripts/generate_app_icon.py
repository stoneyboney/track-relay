#!/usr/bin/env python3
"""Write a solid-color 1024x1024 AppIcon.png for the asset catalog."""

from __future__ import annotations

import struct
import zlib
from pathlib import Path

ICON_DIR = Path(__file__).resolve().parents[1] / "TrackRelayPlanner" / "Assets.xcassets" / "AppIcon.appiconset"
ICON_PATH = ICON_DIR / "AppIcon.png"
# iOS system blue
RGB = (0, 122, 255)


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    chunk = chunk_type + data
    crc = zlib.crc32(chunk) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", crc)


def write_png(path: Path, width: int, height: int, rgb: tuple[int, int, int]) -> None:
    row = bytes([0]) + bytes(rgb) * width
    raw = row * height
    compressed = zlib.compress(raw, 9)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n"
    data += png_chunk(b"IHDR", ihdr)
    data += png_chunk(b"IDAT", compressed)
    data += png_chunk(b"IEND", b"")
    path.write_bytes(data)


def main() -> None:
    ICON_DIR.mkdir(parents=True, exist_ok=True)
    write_png(ICON_PATH, 1024, 1024, RGB)
    (ICON_DIR / "Contents.json").write_text(
        """{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "platform" : "ios",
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
