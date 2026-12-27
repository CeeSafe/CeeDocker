#!/usr/bin/env python3
"""Draws the tray's three icons (32 by 32), stacked containers on green, amber or grey, and the shortcuts' blue one."""
import struct, zlib
from pathlib import Path

N = 32
# Left, top, right, bottom of each container.
BOXES = [(12, 8, 20, 14), (7, 16, 15, 23), (17, 16, 25, 23)]


def cover(x, y, box, radius):
    left, top, right, bottom = box
    dx, dy = max(left + radius - x, x - right + radius, 0), max(top + radius - y, y - bottom + radius, 0)
    return max(0, min(1, radius + 0.5 - (dx * dx + dy * dy) ** 0.5))


def pixel(x, y, colour):
    ink = max(cover(x, y, box, 1.2) for box in BOXES)
    return bytes(round(c + (255 - c) * ink) for c in colour) + bytes([round(255 * cover(x, y, (1, 1, 31, 31), 6))])


def png(colour):
    rows = b"".join(b"\0" + b"".join(pixel(x + 0.5, y + 0.5, colour) for x in range(N)) for y in range(N))
    chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    head = struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")


for name, colour in (("running", (30, 142, 62)), ("busy", (214, 130, 0)), ("off", (110, 114, 120))):
    (Path(__file__).parent / f"{name}.png").write_bytes(png(colour))

# The shortcuts' icon: one PNG in an .ico file.
icon = png((29, 99, 237))
head = struct.pack("<HHHBBBBHHII", 0, 1, 1, N, N, 0, 0, 1, 32, len(icon), 22)
(Path(__file__).parent / "CeeDocker.ico").write_bytes(head + icon)
