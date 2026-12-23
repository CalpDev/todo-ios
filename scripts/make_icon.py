#!/usr/bin/env python3
"""Generate a 1024x1024 opaque RGB AppIcon PNG (blue calendar page with check mark)."""

import math
from pathlib import Path
import struct
import zlib

W = 1024
H = 1024


def clamp_byte(v: float) -> int:
    if v <= 0.0:
        return 0
    if v >= 255.0:
        return 255
    return int(v + 0.5)


def blend_pixel(buf: bytearray, x: int, y: int, r: int, g: int, b: int, alpha: float) -> None:
    if alpha <= 0.0:
        return
    idx = (y * W + x) * 3
    if alpha >= 1.0:
        buf[idx] = r
        buf[idx + 1] = g
        buf[idx + 2] = b
        return
    inv = 1.0 - alpha
    buf[idx] = clamp_byte(buf[idx] * inv + r * alpha)
    buf[idx + 1] = clamp_byte(buf[idx + 1] * inv + g * alpha)
    buf[idx + 2] = clamp_byte(buf[idx + 2] * inv + b * alpha)


def fill_rounded_rect(
    buf: bytearray,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    rad_top: float,
    rad_bottom: float,
    r: int,
    g: int,
    b: int,
    alpha: float = 1.0,
) -> None:
    cx = 0.5 * (x0 + x1)
    cy = 0.5 * (y0 + y1)
    hx = 0.5 * (x1 - x0)
    hy = 0.5 * (y1 - y0)

    ix_min = max(0, int(math.floor(x0 - 1)))
    ix_max = min(W, int(math.ceil(x1 + 1)))
    iy_min = max(0, int(math.floor(y0 - 1)))
    iy_max = min(H, int(math.ceil(y1 + 1)))

    solid_row = bytes((r, g, b)) * (ix_max - ix_min)

    for y in range(iy_min, iy_max):
        py = y + 0.5
        rad = rad_top if py < cy else rad_bottom
        qy = abs(py - cy) - (hy - rad)

        # Fast path for full-width interior rows (not near top/bottom rounded edges).
        if alpha >= 1.0 and qy <= -1.0 and (y0 + 1.0 <= py <= y1 - 1.0):
            sx0 = max(0, int(math.ceil(x0 + 0.5)))
            sx1 = min(W, int(math.floor(x1 - 0.5)))
            if sx1 > sx0:
                row_base = y * W * 3
                buf[row_base + sx0 * 3 : row_base + sx1 * 3] = solid_row[: (sx1 - sx0) * 3]
            for x in range(ix_min, sx0):
                px = x + 0.5
                dist = abs(px - cx) - hx
                cov = max(0.0, min(1.0, 0.5 - dist))
                blend_pixel(buf, x, y, r, g, b, cov)
            for x in range(sx1, ix_max):
                px = x + 0.5
                dist = abs(px - cx) - hx
                cov = max(0.0, min(1.0, 0.5 - dist))
                blend_pixel(buf, x, y, r, g, b, cov)
            continue

        # Fast middle span between left and right corner arcs.
        inner_left = max(ix_min, int(math.ceil(cx - (hx - rad) + 1.0)))
        inner_right = min(ix_max, int(math.floor(cx + (hx - rad) - 1.0)))
        if alpha >= 1.0 and inner_right > inner_left and (y0 + 1.0 <= py <= y1 - 1.0):
            row_base = y * W * 3
            buf[row_base + inner_left * 3 : row_base + inner_right * 3] = solid_row[
                : (inner_right - inner_left) * 3
            ]
            x_ranges = (range(ix_min, inner_left), range(inner_right, ix_max))
        else:
            x_ranges = (range(ix_min, ix_max),)

        oy = max(qy, 0.0)
        for xr in x_ranges:
            for x in xr:
                px = x + 0.5
                qx = abs(px - cx) - (hx - rad)
                ox = max(qx, 0.0)
                dist = math.hypot(ox, oy) + min(max(qx, qy), 0.0) - rad
                cov = max(0.0, min(1.0, 0.5 - dist))
                if cov > 0.0:
                    blend_pixel(buf, x, y, r, g, b, cov * alpha)


def draw_capsule(
    buf: bytearray,
    ax: float,
    ay: float,
    bx: float,
    by: float,
    radius: float,
    r: int,
    g: int,
    b: int,
) -> None:
    vx = bx - ax
    vy = by - ay
    len2 = vx * vx + vy * vy

    ix_min = max(0, int(math.floor(min(ax, bx) - radius - 2)))
    ix_max = min(W, int(math.ceil(max(ax, bx) + radius + 2)))
    iy_min = max(0, int(math.floor(min(ay, by) - radius - 2)))
    iy_max = min(H, int(math.ceil(max(ay, by) + radius + 2)))

    for y in range(iy_min, iy_max):
        py = y + 0.5
        for x in range(ix_min, ix_max):
            px = x + 0.5
            t = ((px - ax) * vx + (py - ay) * vy) / len2 if len2 > 0.0 else 0.0
            if t < 0.0:
                t = 0.0
            elif t > 1.0:
                t = 1.0
            dx = px - (ax + t * vx)
            dy = py - (ay + t * vy)
            dist = math.hypot(dx, dy) - radius
            cov = max(0.0, min(1.0, 0.5 - dist))
            if cov > 0.0:
                blend_pixel(buf, x, y, r, g, b, cov)


def png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def encode_rgb_png(width: int, height: int, rgb: bytearray) -> bytes:
    # Color type 2 = 8-bit truecolor RGB (no alpha channel).
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    stride = width * 3
    raw = bytearray((stride + 1) * height)
    pos = 0
    for y in range(height):
        raw[pos] = 0  # Filter type 0 (None)
        pos += 1
        start = y * stride
        raw[pos : pos + stride] = rgb[start : start + stride]
        pos += stride
    compressed = zlib.compress(bytes(raw), 6)
    return (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", ihdr)
        + png_chunk(b"IDAT", compressed)
        + png_chunk(b"IEND", b"")
    )


def main() -> None:
    buf = bytearray(W * H * 3)

    # 1. Blue vertical background gradient (opaque RGB).
    top_rgb = (36, 132, 250)
    bot_rgb = (13, 64, 176)
    for y in range(H):
        t = y / (H - 1)
        r = clamp_byte(top_rgb[0] + (bot_rgb[0] - top_rgb[0]) * t)
        g = clamp_byte(top_rgb[1] + (bot_rgb[1] - top_rgb[1]) * t)
        b = clamp_byte(top_rgb[2] + (bot_rgb[2] - top_rgb[2]) * t)
        row = bytes((r, g, b)) * W
        buf[y * W * 3 : (y + 1) * W * 3] = row

    # 2. Subtle card drop shadow.
    fill_rounded_rect(buf, 188, 234, 836, 876, 92, 92, 6, 32, 98, alpha=0.25)

    # 3. White calendar page body.
    fill_rounded_rect(buf, 188, 214, 836, 856, 92, 92, 255, 255, 255)

    # 4. Blue calendar top header band + divider strip.
    fill_rounded_rect(buf, 188, 214, 836, 392, 92, 0, 29, 105, 230)
    fill_rounded_rect(buf, 188, 392, 836, 400, 0, 0, 224, 236, 252)

    # 5. Calendar binder rings and sockets.
    for cx in (356, 668):
        fill_rounded_rect(buf, cx - 32, 228, cx + 32, 280, 26, 26, 16, 68, 172)
        fill_rounded_rect(buf, cx - 22, 154, cx + 22, 264, 22, 22, 246, 250, 255)

    # 6. Bold blue check mark inside the calendar page.
    draw_capsule(buf, 356, 620, 468, 728, 40, 24, 104, 232)
    draw_capsule(buf, 468, 728, 682, 498, 40, 24, 104, 232)

    out_path = (
        Path(__file__).resolve().parent.parent
        / "Plan"
        / "Assets.xcassets"
        / "AppIcon.appiconset"
        / "AppIcon.png"
    )
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(encode_rgb_png(W, H, buf))
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
