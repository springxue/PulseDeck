#!/usr/bin/env python3
"""Draw the PulseDeck app icon and assemble a macOS .icns with iconutil."""
from __future__ import annotations

import math
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Resources"
BUILD = ROOT / ".build"
S = 2  # Supersampling factor for crisp anti-aliased edges.
N = 1024 * S


def px(value: float) -> int:
    return int(round(value * S))


def hex_rgb(value: str) -> np.ndarray:
    value = value.lstrip("#")
    return np.array([int(value[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def rounded_mask(box: tuple[float, float, float, float], radius: float) -> Image.Image:
    mask = Image.new("L", (N, N), 0)
    ImageDraw.Draw(mask).rounded_rectangle(tuple(px(v) for v in box), radius=px(radius), fill=255)
    return mask


def rgba_layer() -> Image.Image:
    return Image.new("RGBA", (N, N), (0, 0, 0, 0))


def overlay(base: Image.Image, layer: Image.Image) -> Image.Image:
    return Image.alpha_composite(base, layer)


def make_background() -> Image.Image:
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    u = xx / N
    v = yy / N
    top = hex_rgb("#111ABD")
    mid = hex_rgb("#1A25E7")
    bottom = hex_rgb("#090987")
    t = np.clip((v - 0.06) / 0.92, 0, 1)
    rgb = np.zeros((N, N, 3), dtype=np.float32)
    for c in range(3):
        a = top[c] + (mid[c] - top[c]) * np.clip(t * 2.1, 0, 1)
        b = mid[c] + (bottom[c] - mid[c]) * np.clip((t - 0.40) / 0.60, 0, 1)
        rgb[..., c] = np.where(t < 0.45, a, b)

    def glow(cx: float, cy: float, radius: float, color: str, strength: float, power: float = 2.0) -> None:
        nonlocal rgb
        dist = np.sqrt((u - cx) ** 2 + (v - cy) ** 2) / radius
        alpha = np.clip(1 - dist, 0, 1) ** power * strength
        rgb = rgb * (1 - alpha[..., None]) + hex_rgb(color) * alpha[..., None]

    glow(0.09, 0.05, 0.78, "#273CFF", 0.74, 1.8)
    glow(0.86, 0.15, 0.65, "#1955FF", 0.38, 2.1)
    glow(0.98, 0.80, 0.68, "#D77CFF", 0.88, 1.9)
    glow(0.69, 0.92, 0.50, "#277CFF", 0.64, 2.0)
    glow(0.38, 0.68, 0.55, "#283DFF", 0.28, 2.2)

    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(rgb, "RGB").convert("RGBA")


def ribbon(base: Image.Image, center: tuple[float, float], length: float, thickness: float, angle: float,
           stops: list[tuple[float, tuple[int, int, int, int]]], blur: float) -> Image.Image:
    layer = rgba_layer()
    cx, cy = center
    theta = math.radians(angle)
    dx, dy = math.cos(theta) * length / 2, math.sin(theta) * length / 2
    nx, ny = -math.sin(theta) * thickness / 2, math.cos(theta) * thickness / 2
    points = [(cx - dx + nx, cy - dy + ny), (cx + dx + nx, cy + dy + ny),
              (cx + dx - nx, cy + dy - ny), (cx - dx - nx, cy - dy - ny)]
    # Draw gradient in a horizontal strip, then map it onto the rotated quad by affine transform.
    strip = Image.new("RGBA", (px(length), px(thickness)), (0, 0, 0, 0))
    sd = ImageDraw.Draw(strip)
    for x in range(strip.width):
        pos = x / max(1, strip.width - 1)
        color = stops[0][1]
        for i in range(len(stops) - 1):
            p0, c0 = stops[i]
            p1, c1 = stops[i + 1]
            if p0 <= pos <= p1:
                f = (pos - p0) / max(1e-6, p1 - p0)
                color = tuple(int(c0[k] + (c1[k] - c0[k]) * f) for k in range(4))
                break
        sd.line((x, 0, x, strip.height), fill=color)
    # Rounded ends via alpha mask.
    mask = Image.new("L", strip.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, strip.width - 1, strip.height - 1), radius=strip.height // 2, fill=255)
    strip.putalpha(Image.composite(strip.getchannel("A"), Image.new("L", strip.size, 0), mask))
    # Map unrotated strip (pixel coords) to rotated corners.
    src = [(0, 0), (strip.width, 0), (strip.width, strip.height)]
    dst = [(px(points[0][0]), px(points[0][1])), (px(points[3][0]), px(points[3][1])), (px(points[2][0]), px(points[2][1]))]
    # Solve affine coefficients from source to destination.
    matrix = []
    for (sx, sy), (tx, ty) in zip(src, dst):
        matrix.append([sx, sy, 1, 0, 0, 0, -tx * sx, -tx * sy, -tx])
        matrix.append([0, 0, 0, sx, sy, 1, -ty * sx, -ty * sy, -ty])
    _, _, vt = np.linalg.svd(np.array(matrix, dtype=np.float64))
    coeffs = vt[-1].reshape(3, 3)
    coeffs = coeffs / coeffs[2, 2]
    warped = strip.transform((N, N), Image.Transform.PERSPECTIVE,
                             tuple(coeffs.flatten()[:8]), resample=Image.Resampling.BICUBIC)
    layer = overlay(layer, warped)
    if blur > 0:
        layer = layer.filter(ImageFilter.GaussianBlur(px(blur)))
    return overlay(base, layer)


def glass_panel(base: Image.Image, box: tuple[float, float, float, float], radius: float,
                tint: str, alpha_top: float, alpha_bottom: float, border: float = 0.40) -> Image.Image:
    x0, y0, x1, y1 = (px(v) for v in box)
    w, h = x1 - x0, y1 - y0
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    rgb = hex_rgb(tint)[None, None, :]
    a = (alpha_top + (alpha_bottom - alpha_top) * yy) * 255
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    arr[..., :3] = np.broadcast_to(rgb, (h, w, 3)).astype(np.uint8)
    arr[..., 3] = np.clip(np.broadcast_to(a, (h, w)), 0, 255).astype(np.uint8)
    tile = Image.fromarray(arr, "RGBA")
    layer = rgba_layer()
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=px(radius), fill=255)
    layer.paste(tile, (x0, y0), mask)
    # Specular rim, brighter on the upper-left.
    rim = rgba_layer()
    rd = ImageDraw.Draw(rim)
    rd.rounded_rectangle(tuple(px(v) for v in box), radius=px(radius), outline=(255, 255, 255, int(255 * border)), width=px(2.3))
    rim = rim.filter(ImageFilter.GaussianBlur(px(0.35)))
    # Fade the rim toward the bottom; retain a faint second contour.
    rim_np = np.array(rim).astype(np.float32)
    fade = np.clip(1.05 - yy * 0.43, 0.46, 1.0)
    region = rim_np[y0:y1, x0:x1, :]
    region[..., 3] *= fade
    rim_np[y0:y1, x0:x1, :] = region
    rim = Image.fromarray(np.clip(rim_np, 0, 255).astype(np.uint8), "RGBA")
    # Soft interior sheen near the top-left corner.
    sheen = rgba_layer()
    sd = ImageDraw.Draw(sheen)
    sd.ellipse((px(box[0] + 10), px(box[1] - 100), px(box[0] + 360), px(box[1] + 150)), fill=(255, 255, 255, 23))
    sheen = sheen.filter(ImageFilter.GaussianBlur(px(45)))
    sheen.putalpha(Image.composite(sheen.getchannel("A"), Image.new("L", (N, N), 0), rounded_mask(box, radius)))
    result = overlay(base, layer)
    result = overlay(result, sheen)
    result = overlay(result, rim)
    return result


def draw_icon() -> Image.Image:
    squircle_box = (68, 64, 956, 952)
    squircle_radius = 222
    mask = rounded_mask(squircle_box, squircle_radius)

    bg = make_background()
    # Aurora ribbons flow behind the glass tiles.
    bg = ribbon(bg, (650, 835), 1260, 280, -38,
                [(0.0, (20, 85, 255, 0)), (0.34, (25, 136, 255, 155)), (0.60, (91, 176, 255, 140)),
                 (0.82, (184, 130, 255, 105)), (1.0, (222, 145, 255, 0))], 26)
    bg = ribbon(bg, (710, 800), 1110, 74, -41,
                [(0.0, (80, 231, 255, 0)), (0.40, (107, 232, 255, 195)), (0.66, (204, 204, 255, 155)),
                 (1.0, (240, 190, 255, 0))], 5)
    bg = ribbon(bg, (600, 850), 1060, 28, -41,
                [(0.0, (70, 174, 255, 0)), (0.45, (44, 158, 255, 170)), (1.0, (80, 112, 255, 0))], 7)
    bg = ribbon(bg, (699, 804), 1040, 11, -41,
                [(0.0, (188, 249, 255, 0)), (0.43, (206, 246, 255, 205)), (0.70, (225, 205, 255, 100)),
                 (1.0, (225, 205, 255, 0))], 1.3)

    # Back glass tiles.
    img = bg
    img = glass_panel(img, (146, 164, 458, 424), 82, "#8E9CFF", 0.255, 0.09, 0.48)
    img = glass_panel(img, (484, 164, 878, 424), 82, "#919EFF", 0.235, 0.075, 0.46)
    img = glass_panel(img, (146, 450, 878, 856), 98, "#737BFF", 0.265, 0.115, 0.50)

    # Top-left tile: a luminous capacity ring.
    layer = rgba_layer()
    d = ImageDraw.Draw(layer)
    cx, cy, r = px(302), px(290), px(68)
    width = px(19)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 255, 255, 38), width=width)
    rim = rgba_layer()
    rd = ImageDraw.Draw(rim)
    # Gradient-ish arc: draw successive segments with color interpolation.
    start, end = -90, 168
    steps = 80
    for i in range(steps):
        a0 = start + (end - start) * i / steps
        a1 = start + (end - start) * (i + 1) / steps + 0.6
        t = i / max(1, steps - 1)
        c0, c1 = hex_rgb("#77ECFF"), hex_rgb("#B5A4FF")
        col = tuple(int(v) for v in (c0 + (c1 - c0) * t)) + (255,)
        rd.arc((cx - r, cy - r, cx + r, cy + r), start=a0, end=a1, fill=col, width=width)
    # Round caps.
    for angle, col in [(start, (119, 236, 255, 255)), (end, (181, 164, 255, 255))]:
        ax = cx + (r - width / 2) * math.cos(math.radians(angle))
        ay = cy + (r - width / 2) * math.sin(math.radians(angle))
        rd.ellipse((ax - width / 2, ay - width / 2, ax + width / 2, ay + width / 2), fill=col)
    glow = rim.filter(ImageFilter.GaussianBlur(px(12)))
    img = overlay(img, glow)
    img = overlay(img, rim)
    layer2 = rgba_layer()
    ImageDraw.Draw(layer2).ellipse((px(282), px(270), px(322), px(310)), fill=(230, 252, 255, 236))
    img = overlay(img, layer2)

    # Top-right tile: four rounded activity bars.
    bars = rgba_layer()
    bd = ImageDraw.Draw(bars)
    bar_specs = [(566, 96, "#7BE9FF", "#4DAEFF"), (645, 158, "#78DFFF", "#7C9BFF"),
                 (724, 124, "#B7B0FF", "#A28CFF"), (803, 174, "#FFA8DF", "#D999FF")]
    base_y = 366
    for x, height, top, bottom_hex in bar_specs:
        bar = Image.new("RGBA", (px(40), px(height)), (0, 0, 0, 0))
        arr = np.zeros((px(height), px(40), 4), dtype=np.uint8)
        tt = np.linspace(0, 1, px(height))[:, None]
        c0, c1 = hex_rgb(top), hex_rgb(bottom_hex)
        for c in range(3):
            arr[..., c] = np.clip(c0[c] + (c1[c] - c0[c]) * tt, 0, 255).astype(np.uint8)
        arr[..., 3] = 255
        bar = Image.fromarray(arr, "RGBA")
        bm = Image.new("L", bar.size, 0)
        ImageDraw.Draw(bm).rounded_rectangle((0, 0, bar.width - 1, bar.height - 1), radius=px(20), fill=255)
        bars.paste(bar, (px(x), px(base_y - height)), bm)
    glow = bars.filter(ImageFilter.GaussianBlur(px(11)))
    img = overlay(img, glow)
    img = overlay(img, bars)

    # Bottom wide tile: the heartbeat trace with a soft aqua glow.
    trace_points = [(222, 652), (332, 652), (372, 652), (402, 598), (440, 752), (484, 534),
                    (525, 716), (559, 630), (587, 652), (650, 652), (806, 652)]
    pts = [(px(x), px(y)) for x, y in trace_points]
    trace = rgba_layer()
    td = ImageDraw.Draw(trace)
    td.line(pts, fill=(150, 239, 255, 255), width=px(32), joint="curve")
    for x, y in pts:
        r = px(16)
        td.ellipse((x - r, y - r, x + r, y + r), fill=(150, 239, 255, 255))
    glow = trace.filter(ImageFilter.GaussianBlur(px(28)))
    img = overlay(img, glow)

    white = rgba_layer()
    wd = ImageDraw.Draw(white)
    wd.line(pts, fill=(244, 252, 255, 255), width=px(25), joint="curve")
    for x, y in pts:
        r = px(12.5)
        wd.ellipse((x - r, y - r, x + r, y + r), fill=(244, 252, 255, 255))
    # A subtle aqua-to-lilac tint toward the end of the stroke.
    tint_arr = np.array(white).astype(np.float32)
    gray_alpha = tint_arr[..., 3:4] / 255.0
    tinted = np.zeros_like(tint_arr)
    c0, c1 = hex_rgb("#D9FAFF"), hex_rgb("#D9D7FF")
    gx = np.linspace(0, 1, N, dtype=np.float32)[None, :]
    for c in range(3):
        tinted[..., c] = c0[c] + (c1[c] - c0[c]) * gx
    tinted[..., 3] = tint_arr[..., 3]
    # Preserve main stroke brightness with soft aqua outer edge via a slightly larger blurred underlay.
    img = overlay(img, Image.fromarray(np.clip(tinted, 0, 255).astype(np.uint8), "RGBA"))
    end_x, end_y = pts[-1]
    dot = rgba_layer()
    dd = ImageDraw.Draw(dot)
    dd.ellipse((end_x - px(17), end_y - px(17), end_x + px(17), end_y + px(17)), fill=(119, 238, 255, 255))
    img = overlay(img, dot.filter(ImageFilter.GaussianBlur(px(1))))
    img = overlay(img, dot)

    # Apply the macOS squircle silhouette, plus an outer edge glow and drop shadow.
    masked = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    masked.paste(img, (0, 0), mask)
    rim = rgba_layer()
    rd = ImageDraw.Draw(rim)
    rd.rounded_rectangle(tuple(px(v) for v in squircle_box), radius=px(squircle_radius), outline=(215, 222, 255, 118), width=px(2.4))
    masked = overlay(masked, rim)

    shadow_alpha = mask.filter(ImageFilter.GaussianBlur(px(22)))
    shadow = Image.new("RGBA", (N, N), (3, 3, 45, 0))
    sa = np.array(shadow_alpha).astype(np.float32) * 0.36
    shadow.putalpha(Image.fromarray(np.clip(sa, 0, 255).astype(np.uint8), "L"))
    canvas = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    canvas.alpha_composite(shadow, (0, px(14)))
    canvas = overlay(canvas, masked)
    return canvas.resize((1024, 1024), Image.Resampling.LANCZOS)


def main() -> None:
    RESOURCES.mkdir(parents=True, exist_ok=True)
    BUILD.mkdir(parents=True, exist_ok=True)
    master = draw_icon()
    master_path = BUILD / "AppIcon-1024.png"
    master.save(master_path, "PNG")

    iconset = BUILD / "AppIcon.iconset"
    if iconset.exists():
        shutil.rmtree(iconset)
    iconset.mkdir(parents=True)
    sizes = [(16, "icon_16x16.png"), (32, "icon_16x16@2x.png"), (32, "icon_32x32.png"),
             (64, "icon_32x32@2x.png"), (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
             (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"), (512, "icon_512x512.png"),
             (1024, "icon_512x512@2x.png")]
    for size, name in sizes:
        master.resize((size, size), Image.Resampling.LANCZOS).save(iconset / name, "PNG")
    out = RESOURCES / "AppIcon.icns"
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(out)], check=True)
    print(f"Icon written: {out} ({out.stat().st_size} bytes)")
    print(f"Master PNG: {master_path}")


if __name__ == "__main__":
    main()
