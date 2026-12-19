#!/usr/bin/env python3
"""Generate all launcher icons for Alaa Studio Pro.

Pure Python stdlib (no Pillow needed): draws a gradient rounded square
with a stylized white "A" and a gold spark, supersampled for smooth
edges, and writes PNGs with zlib/struct.

Icon PNGs are intentionally NOT committed to git (text-only repo);
CI runs this script before building.

Outputs per density:
  ic_launcher.png            legacy icon
  ic_launcher_round.png      legacy round icon
  ic_launcher_foreground.png adaptive-icon foreground (transparent)
"""
import math
import pathlib
import struct
import zlib

# (folder, legacy px, foreground px)
DENSITIES = [
    ("mipmap-mdpi", 48, 108),
    ("mipmap-hdpi", 72, 162),
    ("mipmap-xhdpi", 96, 216),
    ("mipmap-xxhdpi", 144, 324),
    ("mipmap-xxxhdpi", 192, 432),
]

NAVY = (23, 29, 51)        # #171D33
VIOLET = (124, 77, 255)    # #7C4DFF
CYAN = (0, 212, 255)       # #00D4FF
GOLD = (245, 200, 107)     # #F5C86B
WHITE = (255, 255, 255)


def write_png(path: pathlib.Path, width: int, height: int, rows) -> None:
    """rows: list of bytes, each row RGBA without filter byte."""
    raw = b"".join(b"\x00" + row for row in rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    path.write_bytes(png)


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def dist_to_segment(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    length_sq = dx * dx + dy * dy
    if length_sq == 0:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / length_sq))
    return math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))


def render(size: int, mode: str):
    """mode: 'legacy' | 'round' | 'foreground'. Returns RGBA rows."""
    ss = 3 if size <= 192 else 2  # supersampling factor
    big = size * ss
    # A geometry in unit space. Adaptive foreground keeps the mark inside
    # the central safe zone; legacy uses more of the canvas.
    if mode == "foreground":
        x0, x1, y_top, y_bot = 0.33, 0.67, 0.30, 0.72
        stroke = 0.045
        spark_c = (0.70, 0.28)
        spark_r = 0.045
    else:
        x0, x1, y_top, y_bot = 0.27, 0.73, 0.24, 0.76
        stroke = 0.052
        spark_c = (0.77, 0.22)
        spark_r = 0.055
    cx = (x0 + x1) / 2
    y_bar = y_top + (y_bot - y_top) * 0.62
    x_bar0 = x0 + (x1 - x0) * 0.22
    x_bar1 = x1 - (x1 - x0) * 0.22
    segments = [
        (x0, y_bot, cx, y_top),
        (cx, y_top, x1, y_bot),
        (x_bar0, y_bar, x_bar1, y_bar),
    ]
    radius = 0.22  # rounded-corner radius (legacy)

    # Render at supersampled resolution into float RGBA accumulator.
    acc = [[0.0, 0.0, 0.0, 0.0] for _ in range(size * size)]
    for by in range(big):
        v = (by + 0.5) / big
        oy = by // ss
        for bx in range(big):
            u = (bx + 0.5) / big
            # Background / mask
            if mode == "foreground":
                bg = None
                inside = True
            elif mode == "round":
                inside = math.hypot(u - 0.5, v - 0.5) <= 0.5
                bg = lerp(VIOLET, CYAN, (u + v) / 2) if inside else None
                if inside:
                    bg = lerp(NAVY, bg, 0.85)
            else:
                # Rounded rect mask
                qx = max(radius - u, u - (1 - radius), 0.0)
                qy = max(radius - v, v - (1 - radius), 0.0)
                inside = math.hypot(qx, qy) <= radius
                bg = None
                if inside:
                    grad = lerp(VIOLET, CYAN, (u + v) / 2)
                    bg = lerp(NAVY, grad, 0.88)
            if not inside:
                continue
            color = bg
            # Spark (4-point star approximated by a diamond)
            su = abs(u - spark_c[0]) / spark_r
            sv = abs(v - spark_c[1]) / spark_r
            if su + sv <= 1.0 or (su <= 0.22 and sv <= 1.0) or (
                sv <= 0.22 and su <= 1.0
            ):
                color = GOLD
            # The A strokes on top
            for (sx1, sy1, sx2, sy2) in segments:
                if dist_to_segment(u, v, sx1, sy1, sx2, sy2) <= stroke / 2:
                    color = WHITE
                    break
            if color is None:
                continue
            idx = oy * size + (bx // ss)
            cell = acc[idx]
            cell[0] += color[0]
            cell[1] += color[1]
            cell[2] += color[2]
            cell[3] += 255
    rows = []
    samples = ss * ss
    for y in range(size):
        row = bytearray()
        for x in range(size):
            r, g, b, a = acc[y * size + x]
            if a <= 0:
                row += b"\x00\x00\x00\x00"
            else:
                # Un-premultiply by coverage for clean edges.
                covered = a / 255.0
                row += bytes(
                    [
                        min(255, round(r / covered)),
                        min(255, round(g / covered)),
                        min(255, round(b / covered)),
                        min(255, round(a / samples)),
                    ]
                )
        rows.append(bytes(row))
    return rows


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    res = root / "android" / "app" / "src" / "main" / "res"
    for folder, legacy_px, fg_px in DENSITIES:
        out_dir = res / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        for name, px, mode in [
            ("ic_launcher.png", legacy_px, "legacy"),
            ("ic_launcher_round.png", legacy_px, "round"),
            ("ic_launcher_foreground.png", fg_px, "foreground"),
        ]:
            write_png(out_dir / name, px, px, render(px, mode))
            print(f"wrote {folder}/{name} ({px}x{px})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
