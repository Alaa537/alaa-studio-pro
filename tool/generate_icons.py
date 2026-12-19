#!/usr/bin/env python3
"""Generate all launcher icons for Alaa Studio Pro.

Pure Python stdlib (no Pillow needed): draws the v5 studio-lens mark,
supersampled for smooth edges, and writes PNGs with zlib/struct.

Design ("studio lens"):
  A deep-midnight disc ringed by three rounded arcs — coral (PDF),
  violet (video) and teal/cyan (images) — like a camera aperture /
  studio lens, with a fine gold inner ring. Inside, a bold white "A"
  whose counter holds a gold play triangle. Simple enough to read at
  48px, distinct from the old gradient-square + A + spark icon.

Icon PNGs are intentionally NOT committed to git (text-only repo);
CI runs this script before building.

Outputs per density:
  ic_launcher.png            legacy icon (rounded square)
  ic_launcher_round.png      legacy round icon
  ic_launcher_foreground.png adaptive-icon foreground (transparent,
                             mark kept inside the 66dp safe zone)
  ic_launcher_monochrome.png Android 13+ themed-icon silhouette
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

# Palette — matches the in-app design tokens / studio gradients.
MIDNIGHT = (11, 14, 26)      # #0B0E1A splash / adaptive background
DISC_TOP = (32, 38, 68)      # #202644
DISC_BOT = (16, 20, 40)      # #101428
GOLD_HI = (255, 224, 150)    # #FFE096
GOLD = (245, 200, 107)       # #F5C86B
GOLD_LO = (214, 158, 62)     # #D69E3E
WHITE = (255, 255, 255)
ICE = (201, 212, 255)        # #C9D4FF lower end of the A gradient
SHADOW = (4, 6, 14)

# The three studios as aperture arcs: (centre angle deg, colour A, colour B).
# Angles in image space: 0 = east, increasing clockwise (y down).
ARCS = [
    (-90.0, (255, 94, 58), (255, 159, 67)),    # PDF   coral -> amber (top)
    (30.0, (0, 184, 148), (0, 212, 255)),      # image teal -> cyan (lower right)
    (150.0, (124, 77, 255), (179, 136, 255)),  # video violet -> lilac (lower left)
]
ARC_SPAN = 102.0  # degrees per arc; leaves an 18-degree gap between arcs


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
    t = max(0.0, min(1.0, t))
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def dist_to_segment(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    length_sq = dx * dx + dy * dy
    if length_sq == 0:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / length_sq))
    return math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))


def in_triangle(px, py, ax, ay, bx, by, cx, cy):
    d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    if d == 0:
        return False
    a = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / d
    b = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / d
    return a >= 0 and b >= 0 and a + b <= 1


def ang_diff(a, b):
    """Smallest signed difference a-b in degrees, in [-180, 180)."""
    return (a - b + 180.0) % 360.0 - 180.0


def mark_color(u, v, scale, monochrome=False):
    """Colour of the studio-lens mark at unit point (u, v), or None.

    `scale` sizes the mark: 1.0 for legacy icons (outer radius 0.35),
    smaller for the adaptive foreground so the whole mark stays inside
    the central safe zone. Monochrome returns a white silhouette
    (ring + A, play triangle knocked out) for themed icons.
    """
    dx, dy = u - 0.5, v - 0.5
    r = math.hypot(dx, dy)
    r_out = 0.35 * scale            # outer edge of the arcs
    arc_w = 0.052 * scale           # arc thickness
    r_mid = r_out - arc_w / 2       # arc centreline radius
    r_gold = r_out - arc_w - 0.020 * scale   # gold ring centreline
    r_disc = r_out - arc_w - 0.006 * scale   # inner disc edge

    # --- A geometry (shared by colour + monochrome) ---
    apex = (0.5, 0.5 - 0.165 * scale)
    foot_l = (0.5 - 0.150 * scale, 0.5 + 0.175 * scale)
    foot_r = (0.5 + 0.150 * scale, 0.5 + 0.175 * scale)
    stroke = 0.047 * scale
    # Gold play triangle in the A's counter (below where a crossbar
    # would sit, between the legs).
    play = (
        (0.5 - 0.042 * scale, 0.5 + 0.018 * scale),
        (0.5 - 0.042 * scale, 0.5 + 0.118 * scale),
        (0.5 + 0.058 * scale, 0.5 + 0.068 * scale),
    )
    in_play = in_triangle(u, v, *play[0], *play[1], *play[2])
    on_a = (
        dist_to_segment(u, v, *foot_l, *apex) <= stroke / 2
        or dist_to_segment(u, v, *apex, *foot_r) <= stroke / 2
    )

    if monochrome:
        on_ring = abs(r - r_mid) <= arc_w / 2 and any(
            abs(ang_diff(math.degrees(math.atan2(dy, dx)), c)) <= ARC_SPAN / 2
            for c, _, _ in ARCS
        )
        if (on_ring or on_a) and not in_play:
            return WHITE
        return None

    if r > r_out:
        return None

    # Inner disc (opaque, so the foreground reads on any background).
    color = None
    if r <= r_disc:
        t = (v - (0.5 - r_disc)) / (2 * r_disc)
        color = lerp(DISC_TOP, DISC_BOT, t)
        # Soft violet glow from the top of the disc.
        glow = max(0.0, 1.0 - math.hypot(u - 0.5, v - (0.5 - r_disc)) / (r_disc * 1.6))
        color = lerp(color, (74, 52, 140), glow * 0.35)

    # Fine gold inner ring, lit from the top.
    if abs(r - r_gold) <= 0.0075 * scale:
        lit = 0.5 - dy / (2 * r_gold) if r_gold else 0.5
        color = lerp(GOLD_LO, GOLD_HI, lit)

    # The three studio arcs with rounded caps.
    if r >= r_mid - arc_w:  # cheap reject before atan2
        ang = math.degrees(math.atan2(dy, dx))
        for centre, col_a, col_b in ARCS:
            d_ang = ang_diff(ang, centre)
            if abs(d_ang) <= ARC_SPAN / 2:
                if abs(r - r_mid) <= arc_w / 2:
                    color = lerp(col_a, col_b, d_ang / ARC_SPAN + 0.5)
                break
            # Rounded cap: distance to the nearer arc endpoint.
            end = centre + (ARC_SPAN / 2 if d_ang > 0 else -ARC_SPAN / 2)
            ex = 0.5 + r_mid * math.cos(math.radians(end))
            ey = 0.5 + r_mid * math.sin(math.radians(end))
            if math.hypot(u - ex, v - ey) <= arc_w / 2:
                color = col_b if d_ang > 0 else col_a
                break

    # The A, then the gold play triangle on top of its counter.
    if on_a:
        t = (v - apex[1]) / (foot_l[1] - apex[1])
        color = lerp(WHITE, ICE, t)
    if in_play:
        t = (v - play[0][1]) / (play[1][1] - play[0][1])
        color = lerp(GOLD_HI, GOLD_LO, t)
    return color


def background(u, v, mode):
    """Colour of the legacy background, or None outside the mask."""
    radius = 0.22  # rounded-corner radius (legacy square)
    if mode == "round":
        if math.hypot(u - 0.5, v - 0.5) > 0.5:
            return None
    else:
        qx = max(radius - u, u - (1 - radius), 0.0)
        qy = max(radius - v, v - (1 - radius), 0.0)
        if math.hypot(qx, qy) > radius:
            return None
    # Diagonal midnight gradient + violet/cyan ambient glows + vignette.
    color = lerp((24, 20, 52), MIDNIGHT, (u + v) / 2)
    glow_v = max(0.0, 1.0 - math.hypot(u - 0.18, v - 0.10) / 0.85)
    color = lerp(color, (62, 38, 130), glow_v * glow_v * 0.55)
    glow_c = max(0.0, 1.0 - math.hypot(u - 0.88, v - 0.95) / 0.8)
    color = lerp(color, (10, 70, 96), glow_c * glow_c * 0.45)
    vig = math.hypot(u - 0.5, v - 0.5) / 0.72
    color = lerp(color, (5, 7, 16), max(0.0, vig - 0.55) * 0.5)
    # Hairline gold inset border — the "premium frame".
    inset = 0.035
    if mode == "round":
        d_edge = 0.5 - math.hypot(u - 0.5, v - 0.5)
    else:
        qx = max(radius - u, u - (1 - radius), 0.0)
        qy = max(radius - v, v - (1 - radius), 0.0)
        d_edge = radius - math.hypot(qx, qy) if (qx or qy) else min(u, v, 1 - u, 1 - v)
    if abs(d_edge - inset) <= 0.004:
        color = lerp(color, GOLD, 0.55)
    return color


def render(size: int, mode: str):
    """mode: 'legacy' | 'round' | 'foreground' | 'monochrome'.

    Returns RGBA rows. Adaptive foreground/monochrome keep the mark
    inside the 66dp-diameter safe zone of the 108dp canvas
    (outer radius 0.35 * 0.84 = 0.294 < 0.306).
    """
    ss = 3 if size <= 192 else 2  # supersampling factor
    big = size * ss
    scale = 0.84 if mode in ("foreground", "monochrome") else 1.0

    # Premultiplied RGBA accumulator.
    acc = [[0.0, 0.0, 0.0, 0.0] for _ in range(size * size)]
    for by in range(big):
        v = (by + 0.5) / big
        oy = by // ss
        for bx in range(big):
            u = (bx + 0.5) / big
            layers = []  # (colour, alpha 0..255), back to front
            if mode in ("legacy", "round"):
                bg = background(u, v, mode)
                if bg is None:
                    continue
                layers.append((bg, 255))
                # Soft drop shadow under the lens disc.
                d_shadow = math.hypot(u - 0.5, v - 0.515)
                if d_shadow <= 0.365:
                    layers.append((SHADOW, round(90 * (1 - d_shadow / 0.365))))
            mark = mark_color(u, v, scale, monochrome=(mode == "monochrome"))
            if mark is not None:
                layers.append((mark, 255))
            if not layers:
                continue
            # Composite layers into one premultiplied sample.
            pr = pg = pb = pa = 0.0
            for (cr, cg, cb), alpha in layers:
                a = alpha / 255.0
                pr = cr * a + pr * (1 - a)
                pg = cg * a + pg * (1 - a)
                pb = cb * a + pb * (1 - a)
                pa = a + pa * (1 - a)
            idx = oy * size + (bx // ss)
            cell = acc[idx]
            cell[0] += pr
            cell[1] += pg
            cell[2] += pb
            cell[3] += pa * 255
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
            ("ic_launcher_monochrome.png", fg_px, "monochrome"),
        ]:
            write_png(out_dir / name, px, px, render(px, mode))
            print(f"wrote {folder}/{name} ({px}x{px})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
