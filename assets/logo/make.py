#!/usr/bin/env python3
"""Draws CeeDocker's logo and all of its icons, into assets/. It needs only Python.

The mark is CeeSafe's C with a shipping container in place of the keyhole: the C is the dock. In the menu bar and the tray
the dock is empty while the engine is stopped.
"""
import math, struct, zlib
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent
TEAL, NAVY, WHITE, AMBER, RIB = (20, 163, 168), (11, 61, 99), (255, 255, 255), (255, 176, 46), (196, 118, 8)

# The mark, around 0, 0: the C's radius and stroke, and the container's width, height and corner.
RADIUS, STROKE = 62.0, 27.0
WIDTH, HEIGHT, CORNER = 74.0, 50.0, 6.0
RIBS, RIB_WIDTH, RIB_INSET = 4, 5.2, 9.0
# The C is open on the right, so its middle is a little left of the picture's.
SHIFT = 5.0


def box_distance(x, y, half_width, half_height, corner):
    dx, dy = abs(x) - half_width + corner, abs(y) - half_height + corner
    return math.hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - corner


def c_distance(x, y):
    if x > 0 and abs(y) < x:  # in the opening: the nearest end is round
        end = RADIUS * math.sqrt(0.5)
        return math.hypot(x - end, abs(y) - end) - STROKE / 2
    return abs(math.hypot(x, y) - RADIUS) - STROKE / 2


def rib_distance(x, y):
    gap = WIDTH / (RIBS + 1)
    return min(
        box_distance(x + WIDTH / 2 - gap * (i + 1), y, RIB_WIDTH / 2, HEIGHT / 2 - RIB_INSET, RIB_WIDTH / 2)
        for i in range(RIBS)
    )


def over(below, colour, alpha):
    r, g, b, a = below
    whole = alpha + a * (1 - alpha)
    if whole == 0:
        return (0, 0, 0, 0)
    return tuple((c * alpha + d * a * (1 - alpha)) / whole for c, d in zip(colour, (r, g, b))) + (whole,)


def picture(size, scale, plate=None, plate_half=0.0, plate_corner=0.0, ink=WHITE, container=AMBER, ribs=True, hollow=False):
    """`size` pixels square, `scale` pixels for a unit of the mark. `plate` gives the background's colour at 0..1, 0..1."""
    rows = []
    for py in range(size):
        row = bytearray([0])
        for px in range(size):
            x, y = px + 0.5 - size / 2, py + 0.5 - size / 2
            cover = lambda d: max(0.0, min(1.0, 0.5 - d))
            colour = (0, 0, 0, 0)
            if plate:
                alpha = cover(box_distance(x, y, plate_half, plate_half, plate_corner))
                if alpha == 0:
                    row += b"\0\0\0\0"
                    continue
                colour = over(colour, plate((x / plate_half + 1) / 2, (y / plate_half + 1) / 2), alpha)
            mx, my = x / scale - SHIFT, y / scale
            colour = over(colour, ink, cover(c_distance(mx, my) * scale))
            if container:
                box = box_distance(mx, my, WIDTH / 2, HEIGHT / 2, CORNER)
                if hollow:
                    box = max(box, -box - 10)
                colour = over(colour, container, cover(box * scale))
                if ribs and box < 0:
                    colour = over(colour, RIB, cover(rib_distance(mx, my) * scale))
            row += bytes([round(c) for c in colour[:3]] + [round(colour[3] * 255)])
        rows.append(bytes(row))
    chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    head = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")


def brand(u, v):
    t = max(0.0, min(1.0, (0.35 * u + v) / (0.35 * 0.35 + 1)))
    return tuple(a + (b - a) * t for a, b in zip(TEAL, NAVY))


def app_icon(size, margin):
    """`margin`: macOS leaves a tenth of the picture free on each side, and Windows nothing."""
    half = size * (0.5 - margin)
    small = size <= 32
    return picture(size, half * (0.0113 if small else 0.0102), brand, half, half * 0.45, ribs=not small)


def icns(pictures):
    body = b"".join(kind + struct.pack(">I", len(png) + 8) + png for kind, png in pictures)
    return b"icns" + struct.pack(">I", len(body) + 8) + body


def ico(pictures):
    out, at = struct.pack("<HHH", 0, 1, len(pictures)), 6 + 16 * len(pictures)
    for size, png in pictures:
        out += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(png), at)
        at += len(png)
    return out + b"".join(png for _, png in pictures)


def hexed(colour):
    return "#%02X%02X%02X" % colour


def mark_svg(ink, x, y, k):
    """The mark with its middle at `x`, `y`, `k` times its size."""
    end = RADIUS * math.sqrt(0.5)
    gap = WIDTH / (RIBS + 1)
    ribs = "".join(
        f'<rect x="{gap * (i + 1) - WIDTH / 2 - RIB_WIDTH / 2:g}" y="{RIB_INSET - HEIGHT / 2:g}" width="{RIB_WIDTH:g}" '
        f'height="{HEIGHT - 2 * RIB_INSET:g}" rx="{RIB_WIDTH / 2:g}"/>'
        for i in range(RIBS)
    )
    return f"""  <g transform="translate({x:g} {y:g}) scale({k:g})">
    <path d="M{end:.2f} {-end:.2f} A{RADIUS:g} {RADIUS:g} 0 1 0 {end:.2f} {end:.2f}" fill="none" stroke="{ink}" stroke-width="{STROKE:g}" stroke-linecap="round"/>
    <rect x="{-WIDTH / 2:g}" y="{-HEIGHT / 2:g}" width="{WIDTH:g}" height="{HEIGHT:g}" rx="{CORNER:g}" fill="{hexed(AMBER)}"/>
    <g fill="{hexed(RIB)}">{ribs}</g>
  </g>
"""


def svg(width, height, body, brand_colours=False):
    defs = f"""  <defs>
    <linearGradient id="brand" x1="0" y1="0" x2="0.35" y2="1">
      <stop offset="0" stop-color="{hexed(TEAL)}"/>
      <stop offset="1" stop-color="{hexed(NAVY)}"/>
    </linearGradient>
  </defs>
""" if brand_colours else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" role="img" aria-label="CeeDocker">
  <title>CeeDocker</title>
{defs}{body}</svg>
"""


def name_path():
    """`CeeDocker` in lines as round as the mark's: no font is needed. Returns its path and its width."""
    base, middle, top = 100, 78, 34  # the baseline, the middle of the small letters, and the capitals' top
    d, x = "", 0
    s = math.sqrt(0.5)
    def small_c(x):
        return f"M{x + 22 + 22 * s:.1f} {middle - 22 * s:.1f}A22 22 0 1 0 {x + 22 + 22 * s:.1f} {middle + 22 * s:.1f}"
    def small_e(x):
        return f"M{x} {middle}H{x + 44}A22 22 0 1 0 {x + 22 + 22 * 0.77:.1f} {middle + 22 * 0.64:.1f}"
    for letter in "CeeDocker":
        if letter == "C":
            d += f"M{x + 33 + 33 * s:.1f} {67 - 33 * s:.1f}A33 33 0 1 0 {x + 33 + 33 * s:.1f} {67 + 33 * s:.1f}"
            x += 75
        elif letter == "e":
            d += small_e(x)
            x += 62
        elif letter == "D":
            d += f"M{x + 2} {top}H{x + 20}A33 33 0 0 1 {x + 20} {base}H{x + 2}Z"
            x += 71
        elif letter == "o":
            d += f"M{x} {middle}A22 22 0 1 0 {x + 44} {middle}A22 22 0 1 0 {x} {middle}Z"
            x += 61
        elif letter == "c":
            d += small_c(x)
            x += 56
        elif letter == "k":
            d += f"M{x + 2} {top - 4}V{base}M{x + 30} 56L{x + 2} 83M{x + 13} 73L{x + 32} {base}"
            x += 47
        elif letter == "r":
            d += f"M{x + 2} 57V{base}M{x + 2} 77A20 20 0 0 1 {x + 21} 57"
            x += 23
    return d, x


def name_svg(ink):
    d, width = name_path()
    plate = '  <rect x="4" y="4" width="120" height="120" rx="27" fill="url(#brand)"/>\n'
    text = f'  <path transform="translate(154 -3)" d="{d}" fill="none" stroke="{ink}" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>\n'
    return svg(154 + width + 10, 128, plate + mark_svg("#FFFFFF", 64 + SHIFT * 0.61, 64, 0.61) + text, True)


if __name__ == "__main__":
    logo, tray = ASSETS / "logo", ASSETS / "tray"
    icon = '  <rect width="256" height="256" rx="57.6" fill="url(#brand)"/>\n' + mark_svg("#FFFFFF", 128 + SHIFT * 1.3, 128, 1.3)
    (logo / "icon.svg").write_text(svg(256, 256, icon, True))
    (logo / "mark.svg").write_text(svg(160, 160, mark_svg(hexed(NAVY), 80 + SHIFT, 80, 1)))
    (logo / "name-on-light.svg").write_text(name_svg(hexed(NAVY)))
    (logo / "name-on-dark.svg").write_text(name_svg("#FFFFFF"))

    made = {size: app_icon(size, 0.098) for size in (32, 64, 128, 256, 512, 1024)}
    kinds = {b"ic11": 32, b"ic12": 64, b"ic07": 128, b"ic08": 256, b"ic13": 256, b"ic09": 512, b"ic14": 512, b"ic10": 1024}
    (ASSETS / "CeeDocker.icns").write_bytes(icns([(kind, made[size]) for kind, size in kinds.items()]))
    (tray / "CeeDocker.ico").write_bytes(ico([(size, app_icon(size, 0.02)) for size in (16, 24, 32, 48, 64, 256)]))

    # Windows' notification area, whose icons have colours of their own.
    for name, colour in (("running", (30, 142, 62)), ("busy", (196, 112, 0)), ("off", (110, 114, 120))):
        png = picture(32, 0.172, lambda u, v: colour, 15.5, 7, container=None if name == "off" else WHITE, ribs=False, hollow=name == "busy")
        (tray / f"{name}.png").write_bytes(png)
    # The menu bar on macOS, 18 points high, which gives them its own colour.
    black = (0, 0, 0)
    for name in ("running", "busy", "off"):
        png = picture(36, 0.225, ink=black, container=None if name == "off" else black, ribs=False, hollow=name == "busy")
        (tray / f"bar-{name}.png").write_bytes(png)
