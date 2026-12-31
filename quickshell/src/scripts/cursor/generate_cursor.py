#!/usr/bin/env python3
"""Dynamic wallpaper-synced illustrated cursor engine for Hyprland (Hyprcursor + Xcursor).

Uses 32 custom-illustrated 256x256 RGBA cursor assets bundled in `quickshell/assets/cursors/`
across 4 badass suites (NO hearts!):
  - valkyrie : VALKYRIE APEX   (faceted stealth fighter, rail-caliper, orbital radar, mecha pincers)
  - reaper   : ONI REAPER      (curved runic cyber-katana, halo kunai, shuriken, oni gauntlets)
  - gremlin  : GREMLIN GLITCH  (horned grinning imp, demon hand, pitchfork, fiery grin vortex, skull)
  - nitro    : NITRO FURY      (rocket dart, sparking plug, exhaust muffler, flaming turbocharger, wrenches)

Recolors glowing saturated accents dynamically to the active Quickshell wallpaper palette
while preserving dark metallic/obsidian shading and pure white hot-spot highlights.
Compiles native Hyprcursor `.hlc` packs (64px + 128px PNGs) and Xcursor binaries (24, 32, 48px).
All 15 cursor roles receive 12 pre-rendered animation frames (20 FPS), with suite-specific fire,
eye, orbit, exhaust, and blade effects; Settings gets matching animated preview tiles.
"""

from __future__ import annotations

import argparse
import colorsys
import io
import json
import math
import os
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


SCRIPT_DIR = Path(__file__).resolve().parent
ASSETS_DIR = SCRIPT_DIR.parents[2] / "assets" / "cursors"
HOTSPOTS_FILE = ASSETS_DIR / "hotspots.json"

STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "quickshell/user/generated"
THEME_STATE_PATH = STATE_DIR / "theme_state.json"
COLORS_JSON_PATH = STATE_DIR / "colors.json"
PREVIEW_DIR = STATE_DIR / "cursor_previews"
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "quickshell/config.json"

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
DATA_HOME = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
THEME_NAME = "Cockpit-HUD"
TARGET_ICON_DIR = DATA_HOME / "icons" / THEME_NAME
LEGACY_ICON_LINK = Path.home() / ".icons" / THEME_NAME

HYPR_SIZES = (64, 128)
XCURSOR_SIZES = (24, 32, 48, 64)
ANIM_FRAME_COUNT = 12
ANIM_DELAY_MS = 50

VALID_STYLES = ("valkyrie", "reaper", "gremlin", "nitro")
LEGACY_STYLE_MAP = {
    "cockpit": "valkyrie",
    "katana": "reaper",
    "demon": "gremlin",
    "cheeky": "nitro",
}
HERO_SHAPES = ("left_ptr", "pointer", "text", "wait", "crosshair", "grab", "grabbing", "not-allowed")


def _hex_to_rgb(h: str) -> tuple[int, int, int]:
    s = h.strip().lstrip("#")
    if len(s) == 8:
        s = s[2:] if s.lower().startswith("ff") else s[:6]
    if len(s) != 6:
        return (232, 141, 64)
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


def _rgb_to_hex(rgb: tuple[int, int, int]) -> str:
    return f"#{max(0, min(255, rgb[0])):02x}{max(0, min(255, rgb[1])):02x}{max(0, min(255, rgb[2])):02x}"


def _mix_hex(a: str, b: str, t: float) -> str:
    ra, ga, ba = _hex_to_rgb(a)
    rb, gb, bb = _hex_to_rgb(b)
    return _rgb_to_hex((
        round(ra + (rb - ra) * t),
        round(ga + (gb - ga) * t),
        round(ba + (bb - ba) * t),
    ))


def _normalize_style(raw: str | None) -> str:
    s = (raw or "valkyrie").strip().lower()
    s = LEGACY_STYLE_MAP.get(s, s)
    return s if s in VALID_STYLES else "valkyrie"


def load_palette() -> dict[str, str]:
    primary = "#e88d40"
    secondary = "#7cc4fa"
    tertiary = "#f4b978"
    bg = "#0c0f15"

    if THEME_STATE_PATH.is_file():
        try:
            st = json.loads(THEME_STATE_PATH.read_text(encoding="utf-8"))
            sem = st.get("semantic") or {}
            acc = sem.get("accent") or {}
            found = sem.get("foundation") or {}
            primary = acc.get("primary") or primary
            secondary = acc.get("secondary") or secondary
            tertiary = acc.get("tertiary") or tertiary
            bg = found.get("background") or bg
        except Exception:
            pass
    elif COLORS_JSON_PATH.is_file():
        try:
            m3 = json.loads(COLORS_JSON_PATH.read_text(encoding="utf-8"))
            primary = m3.get("primary") or primary
            secondary = m3.get("secondary") or secondary
            tertiary = m3.get("tertiary") or tertiary
            bg = m3.get("background") or bg
        except Exception:
            pass

    return {
        "primary": _mix_hex(primary, "#ffffff", 0.14),
        "primary_bright": _mix_hex(primary, "#ffffff", 0.44),
        "secondary": _mix_hex(secondary, "#ffffff", 0.18),
        "tertiary": _mix_hex(tertiary, "#ffffff", 0.24),
        "core": _mix_hex("#10141c", bg, 0.30),
        "metal_hi": "#4d5666",
        "metal_lo": "#171b24",
        "halo": "#05070b",
        "fg": "#ffffff",
    }


def _rgb_to_hsv_np(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Vectorized RGB [0..1] -> HSV [0..1]."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    maxc = np.maximum(np.maximum(r, g), b)
    minc = np.minimum(np.minimum(r, g), b)
    v = maxc
    delta = maxc - minc
    s = np.where(maxc > 1e-6, delta / np.maximum(maxc, 1e-6), 0.0)
    h = np.zeros_like(maxc)
    nz = delta > 1e-6
    inv = np.where(nz, 1.0 / np.maximum(delta, 1e-6), 0.0)
    rm = nz & (maxc == r)
    gm = nz & (maxc == g) & ~rm
    bm = nz & ~rm & ~gm
    h = np.where(rm, ((g - b) * inv) % 6.0, h)
    h = np.where(gm, ((b - r) * inv) + 2.0, h)
    h = np.where(bm, ((r - g) * inv) + 4.0, h)
    h = (h / 6.0) % 1.0
    return h, s, v


def _hsv_to_rgb_np(h: np.ndarray, s: np.ndarray, v: np.ndarray) -> np.ndarray:
    """Vectorized HSV [0..1] -> RGB [0..1]."""
    h6 = (h % 1.0) * 6.0
    i = np.floor(h6).astype(np.int32) % 6
    f = h6 - np.floor(h6)
    p = v * (1.0 - s)
    q = v * (1.0 - s * f)
    t = v * (1.0 - s * (1.0 - f))
    out = np.zeros((*h.shape, 3), dtype=np.float32)
    masks = [i == k for k in range(6)]
    out[masks[0]] = np.stack([v[masks[0]], t[masks[0]], p[masks[0]]], axis=-1)
    out[masks[1]] = np.stack([q[masks[1]], v[masks[1]], p[masks[1]]], axis=-1)
    out[masks[2]] = np.stack([p[masks[2]], v[masks[2]], t[masks[2]]], axis=-1)
    out[masks[3]] = np.stack([p[masks[3]], q[masks[3]], v[masks[3]]], axis=-1)
    out[masks[4]] = np.stack([t[masks[4]], p[masks[4]], v[masks[4]]], axis=-1)
    out[masks[5]] = np.stack([v[masks[5]], p[masks[5]], q[masks[5]]], axis=-1)
    return out


def tint_sprite_to_palette(img: Image.Image, colors: dict[str, str], is_dual_accent: bool = False) -> Image.Image:
    """Shift saturated neon accent pixels to the active wallpaper palette while keeping chrome/obsidian crisp."""
    arr = np.asarray(img.convert("RGBA"), dtype=np.float32) / 255.0
    rgb = arr[..., :3]
    alpha = arr[..., 3]

    pr, pg, pb = [c / 255.0 for c in _hex_to_rgb(colors["primary"])]
    sr, sg, sb = [c / 255.0 for c in _hex_to_rgb(colors["secondary"])]
    ph, ps, _ = colorsys.rgb_to_hsv(pr, pg, pb)
    sh, ss, _ = colorsys.rgb_to_hsv(sr, sg, sb)

    h, s, v = _rgb_to_hsv_np(rgb)

    # Preserve monochrome gunmetal/obsidian/chrome pixels (s < 0.24) and incandescent white cores
    accent_weight = np.clip((s - 0.22) / 0.28, 0.0, 1.0)
    # Also gently protect pure dark outlines
    accent_weight *= np.clip((v - 0.10) / 0.16, 0.0, 1.0)
    # If wallpaper palette is desaturated/monochrome, keep subtle crisp tint rather than turning everything grey
    target_ps = max(0.32, min(0.95, ps))
    target_ss = max(0.28, min(0.92, ss))

    if is_dual_accent:
        # Map cool cyan/blue band (h in [0.42, 0.72]) -> secondary, warm orange/red band -> primary
        is_cool = np.clip(1.0 - np.abs(((h - 0.56 + 0.5) % 1.0) - 0.5) / 0.17, 0.0, 1.0)
        # Circular blend between primary and secondary hues
        new_h = np.where(is_cool > 0.5, sh, ph)
        new_s = np.where(is_cool > 0.5, np.maximum(s * 0.72, target_ss * 0.90), np.maximum(s * 0.78, target_ps * 0.95))
    else:
        new_h = np.full_like(h, ph)
        # Preserve saturation variance so glowing cores feel vibrant
        new_s = np.clip(np.maximum(s * 0.65, target_ps * 0.92) * np.clip(s / 0.55, 0.55, 1.0), 0.0, 1.0)

    # Keep luminance punchy while shifting hue
    recolored = _hsv_to_rgb_np(new_h, new_s, v)
    blended = rgb * (1.0 - accent_weight[..., None]) + recolored * accent_weight[..., None]
    out = np.dstack([np.clip(blended, 0.0, 1.0), alpha])
    return Image.fromarray(np.round(out * 255.0).astype(np.uint8), mode="RGBA")


def _load_hotspots() -> dict[str, dict[str, list[float]]]:
    if HOTSPOTS_FILE.is_file():
        try:
            return json.loads(HOTSPOTS_FILE.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {}


def _load_suite_sprites(style: str, colors: dict[str, str], sync_colors: bool) -> tuple[dict[str, Image.Image], dict[str, list[float]]]:
    sdir = ASSETS_DIR / style
    all_hs = _load_hotspots()
    suite_hs = dict(all_hs.get(style, {}))
    sprites: dict[str, Image.Image] = {}
    dual = (style == "nitro")

    for sh in HERO_SHAPES:
        p = sdir / f"{sh}.png"
        im = Image.open(p).convert("RGBA")
        if sync_colors:
            im = tint_sprite_to_palette(im, colors, is_dual_accent=dual)
        sprites[sh] = im
        if sh not in suite_hs:
            suite_hs[sh] = [0.08, 0.06] if sh in ("left_ptr", "pointer") else [0.50, 0.50]

    return sprites, suite_hs


def _make_progress_frames(base_ptr: Image.Image, wait_img: Image.Image, n: int) -> list[Image.Image]:
    """Composite default arrow (top-left) + rotating mini wait spinner (bottom-right)."""
    size = 256
    ptr_sz = 188
    spin_sz = 114
    ptr_small = base_ptr.resize((ptr_sz, ptr_sz), Image.Resampling.LANCZOS)
    wait_small = wait_img.resize((spin_sz, spin_sz), Image.Resampling.LANCZOS)
    frames: list[Image.Image] = []
    for i in range(n):
        canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        canvas.alpha_composite(ptr_small, (0, 0))
        ang = -(360.0 / n) * i
        rot = wait_small.rotate(ang, resample=Image.Resampling.BICUBIC, expand=False)
        canvas.alpha_composite(rot, (size - spin_sz - 6, size - spin_sz - 6))
        frames.append(canvas)
    return frames


def _make_wait_frames(wait_img: Image.Image, n: int) -> list[Image.Image]:
    """Smooth 12-frame bicubic rotation of the illustrated spinner."""
    frames: list[Image.Image] = []
    for i in range(n):
        ang = -(360.0 / n) * i
        rot = wait_img.rotate(ang, resample=Image.Resampling.BICUBIC, expand=False)
        frames.append(rot)
    return frames


def _draw_flame(draw: ImageDraw.ImageDraw, x: float, y: float, direction: tuple[float, float],
                phase: float, length: float, color: tuple[int, int, int]) -> None:
    """Draw a compact flickering exhaust lick from a cursor sprite anchor."""
    dx, dy = direction
    mag = max(1e-6, math.hypot(dx, dy))
    dx, dy = dx / mag, dy / mag
    px, py = -dy, dx
    flicker = 0.80 + 0.20 * math.sin(phase * math.tau * 2.0)
    sway = math.sin(phase * math.tau + 0.7) * length * 0.10
    bx, by = x + px * sway, y + py * sway
    tip_x, tip_y = bx + dx * length * flicker, by + dy * length * flicker
    mid_x, mid_y = bx + dx * length * 0.54, by + dy * length * 0.54
    width = length * (0.22 + 0.025 * math.sin(phase * math.tau * 3.0))
    draw.polygon([
        (bx - px * width, by - py * width),
        (bx + px * width, by + py * width),
        (mid_x + px * width * 0.45, mid_y + py * width * 0.45),
        (tip_x, tip_y),
        (mid_x - px * width * 0.45, mid_y - py * width * 0.45),
    ], fill=(*color, 235))
    inner_len = length * (0.55 + 0.12 * math.sin(phase * math.tau + 1.1))
    inner_w = width * 0.48
    inner_tip = (bx + dx * inner_len, by + dy * inner_len)
    draw.polygon([
        (bx - px * inner_w, by - py * inner_w),
        (bx + px * inner_w, by + py * inner_w),
        (bx + dx * inner_len * 0.55 + px * inner_w * 0.4,
         by + dy * inner_len * 0.55 + py * inner_w * 0.4),
        inner_tip,
        (bx + dx * inner_len * 0.55 - px * inner_w * 0.4,
         by + dy * inner_len * 0.55 - py * inner_w * 0.4),
    ], fill=(255, 178, 45, 245))


def _draw_flame_lick(draw: ImageDraw.ImageDraw, start: tuple[float, float],
                     direction: tuple[float, float], length: float, width: float,
                     bend: float, color: tuple[int, int, int], alpha: int) -> None:
    """Draw one curved, tapered tongue with a rounded belly and an offset tip."""
    dx, dy = direction
    mag = max(1e-6, math.hypot(dx, dy))
    dx, dy = dx / mag, dy / mag
    px, py = -dy, dx
    sx, sy = start
    # Build a smooth curved centerline and rounded belly instead of a straight
    # pointed polygon. The slight asymmetric ripples make the licks feel wispy.
    points: list[tuple[float, float]] = []
    samples = 18
    for i in range(samples):
        t = i / (samples - 1)
        scale = math.sin(math.pi * t) ** 0.72
        scale *= 0.88 + 0.12 * math.sin(t * math.tau * 1.35 + bend * 0.15)
        along = length * t
        side = bend * math.sin(math.pi * t) + width * 0.20 * math.sin(t * math.tau * 0.8)
        points.append((sx + dx * along + px * (side + width * scale),
                       sy + dy * along + py * (side + width * scale)))
    for i in range(samples - 1, -1, -1):
        t = i / (samples - 1)
        scale = math.sin(math.pi * t) ** 0.72
        scale *= 0.88 + 0.12 * math.sin(t * math.tau * 1.35 + bend * 0.15)
        along = length * t
        side = bend * math.sin(math.pi * t) + width * 0.20 * math.sin(t * math.tau * 0.8)
        points.append((sx + dx * along + px * (side - width * scale),
                       sy + dy * along + py * (side - width * scale)))
    draw.polygon(points, fill=(*color, alpha))


def _draw_gremlin_tail(draw: ImageDraw.ImageDraw, phase: float,
                       fire: tuple[int, int, int]) -> None:
    """Whip only the Gremlin tail tip and keep the flame localized there."""
    tau = phase * math.tau

    def whip(seed: float) -> float:
        # A seeded mix of looped harmonics reads as irregular lash motion while
        # returning smoothly to the same pose at the loop boundary.
        return (0.46 * math.sin(tau + seed * 1.71)
                + 0.27 * math.sin(2.0 * tau + seed * 3.13 + 0.8)
                + 0.17 * math.sin(3.0 * tau + seed * 4.77 + 2.1)
                + 0.10 * math.sin(5.0 * tau + seed * 6.19 + 1.4))

    lash = whip(0.7)
    recoil = whip(2.2)
    snap = whip(4.1)
    # The original curl and lower tail remain static. Only the final upswept
    # section moves, pivoting from the original silhouette near the tail's end.
    p0 = (210.0, 198.0)
    tip_x = 220.0 + 14.0 * lash
    tip_y = 160.0 + 15.0 * recoil
    p1 = (212.0 + 2.0 * whip(1.4), 184.0 + 3.0 * whip(3.0))
    p2 = (tip_x - 6.0 + 3.0 * snap, tip_y + 16.0 + 4.0 * whip(5.6))
    p3 = (tip_x, tip_y)

    def point(t: float) -> tuple[float, float]:
        u = 1.0 - t
        return (u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
                u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1])

    path = [point(i / 20.0) for i in range(21)]
    # Preserve the metal tail styling on this short animated segment; fire is
    # painted only around its tip below.
    draw.line(path, fill=(8, 9, 14, 255), width=14, joint="curve")
    draw.line(path, fill=(38, 40, 48, 255), width=9, joint="curve")
    draw.line(path, fill=(111, 88, 72, 235), width=4, joint="curve")
    draw.line(path, fill=(*fire, 190), width=1, joint="curve")

    tangent_a, tangent_b = point(0.82), point(0.98)
    tx, ty = tangent_b[0] - tangent_a[0], tangent_b[1] - tangent_a[1]
    mag = max(1e-6, math.hypot(tx, ty))
    tx, ty = tx / mag, ty / mag
    # Short, separate flame locks cluster around the moving tip, leaving the
    # stable tail shaft clear. Their direction and length flicker independently.
    for index, (offset, base_length, bend) in enumerate((
            (-1.05, 21.0, -5.0), (-0.35, 25.0, -2.0),
            (0.42, 23.0, 3.5), (1.10, 18.0, 6.0))):
        flicker = (0.68 * math.sin(tau * (1.8 + index * 0.13) + index * 1.7)
                   + 0.32 * math.sin(tau * 3.7 + index * 2.4))
        angle = offset + 0.18 * flicker
        ca, sa = math.cos(angle), math.sin(angle)
        direction = (tx * ca - ty * sa, tx * sa + ty * ca)
        root = (p3[0] - tx * (2.5 + 1.2 * flicker), p3[1] - ty * (2.5 + 1.2 * flicker))
        length = base_length * (0.78 + 0.22 * (0.5 + 0.5 * flicker))
        _draw_flame_lick(draw, root, direction, length, 5.6 + flicker,
                         bend + 2.0 * flicker, (194, 45, 12), 240)
        _draw_flame_lick(draw, (root[0] - tx * 1.2, root[1] - ty * 1.2), direction,
                         length * 0.66, 3.3, bend * 0.45, fire, 250)
    _draw_flame_lick(draw, (p3[0] - tx * 4.0, p3[1] - ty * 4.0), (tx, ty),
                     17.0 + 3.0 * snap, 2.6, 0.0, (255, 225, 142), 245)


def _draw_orbit_trace(draw: ImageDraw.ImageDraw, style: str, phase: float,
                      primary: tuple[int, int, int]) -> None:
    """Sweep a bright energy segment around the built-in ring on the link cursor."""
    if style == "valkyrie":
        cx, cy, rx, ry, tilt = 143.0, 144.0, 67.0, 45.0, math.radians(-48.0)
    else:
        cx, cy, rx, ry, tilt = 153.0, 168.0, 49.0, 19.0, math.radians(-32.0)

    def point(angle: float) -> tuple[float, float]:
        ex, ey = rx * math.cos(angle), ry * math.sin(angle)
        return (cx + ex * math.cos(tilt) - ey * math.sin(tilt),
                cy + ex * math.sin(tilt) + ey * math.cos(tilt))

    start = phase * math.tau
    points = [point(start + (math.tau * 0.20 * j / 12.0)) for j in range(13)]
    draw.line(points, fill=(*primary, 105), width=13, joint="curve")
    draw.line(points, fill=(*primary, 245), width=5, joint="curve")
    hx, hy = points[-1]
    draw.ellipse((hx - 5, hy - 5, hx + 5, hy + 5), fill=(255, 255, 245, 255))


def _animate_sprite_frame(img: Image.Image, style: str, shape: str, frame: int,
                          frame_count: int, colors: dict[str, str]) -> Image.Image:
    """Add a fast, palette-aware moving highlight and suite-specific sprite effects."""
    base = img.convert("RGBA")
    if (style, shape) == ("gremlin", "left_ptr"):
        # Clear only the original upswept tip; keep the body's tail curl intact.
        tail_mask = Image.new("L", base.size, 0)
        tail_mask_draw = ImageDraw.Draw(tail_mask)
        original_tip = [(207, 207), (210, 195), (214, 184), (222, 171), (237, 160)]
        tail_mask_draw.line(original_tip, fill=255, width=15, joint="curve")
        pixels = np.asarray(base).copy()
        pixels[ np.asarray(tail_mask) > 0, 3] = 0
        base = Image.fromarray(pixels, mode="RGBA")
    arr = np.asarray(base, dtype=np.float32)
    rgb = arr[..., :3] / 255.0
    alpha = arr[..., 3] / 255.0
    _, saturation, value = _rgb_to_hsv_np(rgb)
    accent = np.clip((saturation - 0.20) / 0.34, 0.0, 1.0)
    accent *= np.clip((value - 0.10) / 0.24, 0.0, 1.0) * alpha

    phase = frame / max(1, frame_count)
    yy, xx = np.mgrid[0:base.height, 0:base.width].astype(np.float32)
    directions = {
        "valkyrie": (0.80, 0.60),
        "reaper": (0.72, 0.69),
        "gremlin": (0.91, 0.41),
        "nitro": (0.83, 0.56),
    }
    dx, dy = directions.get(style, (0.8, 0.6))
    sweep_pos = (xx * dx + yy * dy) / 256.0
    sweep = np.clip((np.cos((sweep_pos * 1.35 - phase) * math.tau) - 0.48) / 0.52, 0.0, 1.0) ** 3
    highlight = accent * sweep * 0.52
    lit = np.clip(rgb + (1.0 - rgb) * highlight[..., None], 0.0, 1.0)
    lit_rgba = np.dstack([lit, alpha])
    shining = Image.fromarray(np.round(lit_rgba * 255.0).astype(np.uint8), mode="RGBA")

    # A restrained halo makes the accent travel visible without washing out the dark metal.
    mask = Image.fromarray(np.round(accent * 255.0).astype(np.uint8), mode="L")
    halo_alpha = mask.filter(ImageFilter.GaussianBlur(7.0))
    halo_strength = 0.11 + 0.11 * (0.5 + 0.5 * math.sin(phase * math.tau))
    halo_alpha = halo_alpha.point(lambda a: round(a * halo_strength))
    halo = Image.new("RGBA", base.size, (*_hex_to_rgb(colors["primary_bright"]), 0))
    halo.putalpha(halo_alpha)
    out = halo
    out.alpha_composite(shining)

    effect = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(effect)
    primary = _hex_to_rgb(colors["primary_bright"])
    fire = _hex_to_rgb(_mix_hex("#ff5a18", colors["primary_bright"], 0.18))

    if shape == "pointer" and style in ("valkyrie", "reaper"):
        _draw_orbit_trace(draw, style, phase, primary)

    flames: list[tuple[float, float, tuple[float, float], float]] = []
    if (style, shape) == ("valkyrie", "left_ptr"):
        flames.append((218, 222, (0.66, 0.75), 28))
    elif (style, shape) == ("nitro", "left_ptr"):
        flames.append((201, 208, (0.64, 0.78), 35))
    elif (style, shape) == ("gremlin", "pointer"):
        flames.append((50, 48, (-0.64, -0.77), 20))

    for fx, fy, direction, length in flames:
        _draw_flame(draw, fx, fy, direction, phase, length, fire)

    if (style, shape) == ("gremlin", "left_ptr"):
        _draw_gremlin_tail(draw, phase, fire)
        eye_brightness = 0.55 + 0.45 * math.sin(phase * math.tau * 2.0)
        for ex, ey, radius in ((107, 90, 15), (146, 82, 13)):
            a = round(45 + 55 * eye_brightness)
            draw.ellipse((ex - radius, ey - radius, ex + radius, ey + radius), fill=(*fire, a))
            draw.ellipse((ex - 4, ey - 4, ex + 4, ey + 4), fill=(255, 245, 215, 200))

    if (style, shape) == ("nitro", "pointer"):
        cx, cy = 51.0, 53.0
        angle = phase * math.tau
        for spoke in range(4):
            a = angle + spoke * math.pi / 2.0
            inner = 9.0 + 2.0 * math.sin(angle + spoke)
            outer = 17.0 + 3.0 * math.sin(angle + spoke * 0.7)
            draw.line((cx + math.cos(a) * inner, cy + math.sin(a) * inner,
                       cx + math.cos(a) * outer, cy + math.sin(a) * outer),
                      fill=(255, 249, 225, 240), width=3)

    if effect.getbbox():
        glow = effect.filter(ImageFilter.GaussianBlur(5.0))
        glow.putalpha(glow.getchannel("A").point(lambda a: round(a * 0.44)))
        out.alpha_composite(glow)
        out.alpha_composite(effect)
    return out


def _make_help_img(base_ptr: Image.Image, colors: dict[str, str]) -> Image.Image:
    """Composite default arrow + beveled obsidian glowing '?' badge."""
    size = 256
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ptr_small = base_ptr.resize((192, 192), Image.Resampling.LANCZOS)
    canvas.alpha_composite(ptr_small, (0, 0))

    draw = ImageDraw.Draw(canvas)
    cx, cy, r = 188, 188, 52
    draw.ellipse([cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6], fill=_hex_to_rgb(colors["halo"]) + (240,))
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=_hex_to_rgb(colors["core"]) + (245,),
                 outline=_hex_to_rgb(colors["primary_bright"]) + (255,), width=7)
    try:
        font = ImageFont.truetype("/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Bold.ttf", 64)
    except Exception:
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 64)
        except Exception:
            font = ImageFont.load_default()
    draw.text((cx, cy - 2), "?", anchor="mm", font=font, fill=_hex_to_rgb(colors["primary_bright"]) + (255,))
    return canvas


def _svg_to_pil(svg_text: str, size: int = 256) -> Image.Image:
    proc = subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), "-f", "png", "-"],
        input=svg_text.encode("utf-8"),
        capture_output=True,
        check=True,
    )
    return Image.open(io.BytesIO(proc.stdout)).convert("RGBA")


def _utility_resize_img(colors: dict[str, str], angle_deg: float) -> Image.Image:
    """Rich metallic beveled resize arrow matching the illustrated suite quality."""
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="256" height="256">
  <defs>
    <linearGradient id="metal" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{colors['metal_hi']}"/>
      <stop offset="48%" stop-color="{colors['core']}"/>
      <stop offset="100%" stop-color="{colors['metal_lo']}"/>
    </linearGradient>
  </defs>
  <g transform="rotate({angle_deg}, 32, 32)" stroke-linejoin="round" stroke-linecap="round">
    <path d="M 6,32 L 19,20 L 19,27.5 L 45,27.5 L 45,20 L 58,32 L 45,44 L 45,36.5 L 19,36.5 L 19,44 Z"
          fill="{colors['halo']}" stroke="{colors['halo']}" stroke-width="4.4" opacity="0.95"/>
    <path d="M 6,32 L 19,20 L 19,27.5 L 45,27.5 L 45,20 L 58,32 L 45,44 L 45,36.5 L 19,36.5 L 19,44 Z"
          fill="url(#metal)" stroke="{colors['primary_bright']}" stroke-width="2.0"/>
    <line x1="20" y1="32" x2="44" y2="32" stroke="{colors['primary']}" stroke-width="2.0" opacity="0.9"/>
    <circle cx="32" cy="32" r="2.8" fill="{colors['fg']}"/>
  </g>
</svg>"""
    return _svg_to_pil(svg, 256)


def _utility_move_img(colors: dict[str, str]) -> Image.Image:
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="256" height="256">
  <defs>
    <linearGradient id="metal" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="{colors['metal_hi']}"/>
      <stop offset="50%" stop-color="{colors['core']}"/>
      <stop offset="100%" stop-color="{colors['metal_lo']}"/>
    </linearGradient>
  </defs>
  <g stroke-linejoin="round" stroke-linecap="round">
    <path d="M 32,6 L 41,17 L 35.5,17 L 35.5,28.5 L 47,28.5 L 47,23 L 58,32 L 47,41 L 47,35.5 L 35.5,35.5 L 35.5,47 L 41,47 L 32,58 L 23,47 L 28.5,47 L 28.5,35.5 L 17,35.5 L 17,41 L 6,32 L 17,23 L 17,28.5 L 28.5,28.5 L 28.5,17 L 23,17 Z"
          fill="{colors['halo']}" stroke="{colors['halo']}" stroke-width="4.4" opacity="0.95"/>
    <path d="M 32,6 L 41,17 L 35.5,17 L 35.5,28.5 L 47,28.5 L 47,23 L 58,32 L 47,41 L 47,35.5 L 35.5,35.5 L 35.5,47 L 41,47 L 32,58 L 23,47 L 28.5,47 L 28.5,35.5 L 17,35.5 L 17,41 L 6,32 L 17,23 L 17,28.5 L 28.5,28.5 L 28.5,17 L 23,17 Z"
          fill="url(#metal)" stroke="{colors['primary_bright']}" stroke-width="2.0"/>
    <circle cx="32" cy="32" r="3.6" fill="{colors['primary']}" stroke="{colors['fg']}" stroke-width="1.2"/>
  </g>
</svg>"""
    return _svg_to_pil(svg, 256)


def _shape_specs(style: str, colors: dict[str, str], sync_colors: bool) -> list[dict]:
    sprites, hs = _load_suite_sprites(style, colors, sync_colors)
    ptr_hx, ptr_hy = hs["left_ptr"]
    lnk_hx, lnk_hy = hs["pointer"]

    # Scale hotspot for the 188/256 composited default arrow inside progress/help
    prog_hx, prog_hy = round(ptr_hx * (188.0 / 256.0), 3), round(ptr_hy * (188.0 / 256.0), 3)
    help_hx, help_hy = round(ptr_hx * (192.0 / 256.0), 3), round(ptr_hy * (192.0 / 256.0), 3)

    specs = [
        {
            "name": "left_ptr",
            "hx": ptr_hx, "hy": ptr_hy,
            "frames": [sprites["left_ptr"]],
            "overrides": ["default", "arrow", "top_left_arrow", "left-arrow"],
        },
        {
            "name": "pointer",
            "hx": lnk_hx, "hy": lnk_hy,
            "frames": [sprites["pointer"]],
            "overrides": ["hand", "hand1", "hand2", "pointing_hand"],
        },
        {
            "name": "text",
            "hx": 0.50, "hy": 0.50,
            "frames": [sprites["text"]],
            "overrides": ["xterm", "ibeam", "vertical-text"],
        },
        {
            "name": "crosshair",
            "hx": 0.50, "hy": 0.50,
            "frames": [sprites["crosshair"]],
            "overrides": ["cross", "tcross", "plus", "cell", "color-picker"],
        },
        {
            "name": "progress",
            "hx": prog_hx, "hy": prog_hy,
            "frames": _make_progress_frames(sprites["left_ptr"], sprites["wait"], ANIM_FRAME_COUNT),
            "delay": ANIM_DELAY_MS,
            "overrides": ["left_ptr_watch", "half-busy"],
        },
        {
            "name": "wait",
            "hx": 0.50, "hy": 0.50,
            "frames": _make_wait_frames(sprites["wait"], ANIM_FRAME_COUNT),
            "delay": ANIM_DELAY_MS,
            "overrides": ["watch"],
        },
        {
            "name": "move",
            "hx": 0.50, "hy": 0.50,
            "frames": [_utility_move_img(colors)],
            "overrides": ["fleur", "all-scroll", "size_all"],
        },
        {
            "name": "grab",
            "hx": 0.50, "hy": 0.50,
            "frames": [sprites["grab"]],
            "overrides": ["openhand", "hand3"],
        },
        {
            "name": "grabbing",
            "hx": 0.50, "hy": 0.50,
            "frames": [sprites["grabbing"]],
            "overrides": ["closedhand", "dnd-move", "dnd-none", "dnd-copy", "dnd-link"],
        },
        {
            "name": "ew-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [_utility_resize_img(colors, 0)],
            "overrides": ["sb_h_double_arrow", "h_double_arrow", "col-resize", "e-resize", "w-resize", "left_side", "right_side", "size_hor"],
        },
        {
            "name": "ns-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [_utility_resize_img(colors, 90)],
            "overrides": ["sb_v_double_arrow", "v_double_arrow", "row-resize", "n-resize", "s-resize", "top_side", "bottom_side", "size_ver"],
        },
        {
            "name": "nwse-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [_utility_resize_img(colors, 45)],
            "overrides": ["bd_double_arrow", "size_fdiag", "nw-resize", "se-resize", "top_left_corner", "bottom_right_corner"],
        },
        {
            "name": "nesw-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [_utility_resize_img(colors, -45)],
            "overrides": ["fd_double_arrow", "size_bdiag", "ne-resize", "sw-resize", "top_right_corner", "bottom_left_corner"],
        },
        {
            "name": "not-allowed",
            "hx": 0.50, "hy": 0.50,
            "frames": [sprites["not-allowed"]],
            "overrides": ["crossed_circle", "no-drop"],
        },
        {
            "name": "help",
            "hx": help_hx, "hy": help_hy,
            "frames": [_make_help_img(sprites["left_ptr"], colors)],
            "overrides": ["question_arrow", "whats_this"],
        },
    ]

    # Give every cursor role an animated sequence. Existing wait/progress rotations
    # remain intact, with the accent animation layered on each of their frames.
    for spec in specs:
        source_frames = spec["frames"]
        spec["frames"] = [
            _animate_sprite_frame(source_frames[i % len(source_frames)], style,
                                  spec["name"], i, ANIM_FRAME_COUNT, colors)
            for i in range(ANIM_FRAME_COUNT)
        ]
        spec["delay"] = ANIM_DELAY_MS

    return specs


def export_previews(colors: dict[str, str], sync_colors: bool) -> Path:
    """Export animated previews for the four cursor roles shown in Settings."""
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    for style_id in VALID_STYLES:
        specs = {spec["name"]: spec for spec in _shape_specs(style_id, colors, sync_colors)}
        for shape, out_name in (("left_ptr", "default"), ("pointer", "pointer"), ("text", "text"), ("wait", "wait")):
            frames = [frame.resize((112, 112), Image.Resampling.LANCZOS)
                      for frame in specs[shape]["frames"]]
            stem = PREVIEW_DIR / f"{style_id}_{out_name}"
            frames[0].save(stem.with_suffix(".png"), optimize=True)
            frames[0].save(stem.with_suffix(".gif"), save_all=True,
                           append_images=frames[1:], duration=ANIM_DELAY_MS,
                           loop=0, disposal=2, optimize=True)
    return PREVIEW_DIR


def _pil_to_xcursor_bgra(im: Image.Image) -> bytes:
    """Convert RGBA PIL image into premultiplied BGRA bytes for Xcursor."""
    arr = np.asarray(im.convert("RGBA"), dtype=np.uint16)
    alpha = arr[..., 3:4]
    rgb = (arr[..., :3] * alpha + 127) // 255
    bgra = np.concatenate([rgb[..., 2:3], rgb[..., 1:2], rgb[..., 0:1], alpha], axis=-1).astype(np.uint8)
    return bgra.tobytes()


def _write_xcursor(frames_by_size: list[tuple[int, int, int, int, bytes]], out_path: Path) -> None:
    n = len(frames_by_size)
    header_size = 16
    toc_entry_size = 12
    img_header_size = 36
    toc_bytes = bytearray()
    img_bytes = bytearray()
    offset = header_size + n * toc_entry_size

    for nom_size, hx, hy, delay_ms, bgra in frames_by_size:
        toc_bytes += struct.pack("<III", 0xFFFD0002, nom_size, offset)
        img_hdr = struct.pack(
            "<IIIIIIIII",
            img_header_size,
            0xFFFD0002,
            nom_size,
            1,
            nom_size,
            nom_size,
            hx,
            hy,
            delay_ms,
        )
        img_bytes += img_hdr + bgra
        offset += img_header_size + len(bgra)

    file_hdr = struct.pack("<4sIII", b"Xcur", header_size, 0x00010000, n)
    out_path.write_bytes(file_hdr + toc_bytes + img_bytes)


def _read_cursor_cfg() -> tuple[int, str, bool]:
    sz, st, sync = 48, "valkyrie", True
    try:
        cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        cur = ((cfg.get("appearance") or {}).get("cursor") or {})
        if "size" in cur:
            sz = max(16, min(96, int(cur["size"])))
        if "style" in cur:
            st = _normalize_style(str(cur["style"]))
        if "themeSync" in cur:
            sync = bool(cur["themeSync"])
    except Exception:
        pass
    return sz, st, sync


def _update_gtk_settings(ini_path: Path, theme_name: str, size_px: int) -> None:
    """Update cursor keys in GTK3/GTK4 settings.ini while preserving all other settings."""
    ini_path.parent.mkdir(parents=True, exist_ok=True)
    if ini_path.is_file():
        lines = ini_path.read_text(encoding="utf-8").splitlines()
    else:
        lines = ["[Settings]"]

    has_settings = any(l.strip() == "[Settings]" for l in lines)
    if not has_settings:
        lines.insert(0, "[Settings]")

    out: list[str] = []
    in_settings = False
    wrote_name = False
    wrote_size = False

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_settings:
                if not wrote_name:
                    out.append(f"gtk-cursor-theme-name={theme_name}")
                    wrote_name = True
                if not wrote_size:
                    out.append(f"gtk-cursor-theme-size={size_px}")
                    wrote_size = True
            in_settings = (stripped == "[Settings]")
            out.append(line)
            continue
        if in_settings and stripped.startswith("gtk-cursor-theme-name="):
            out.append(f"gtk-cursor-theme-name={theme_name}")
            wrote_name = True
        elif in_settings and stripped.startswith("gtk-cursor-theme-size="):
            out.append(f"gtk-cursor-theme-size={size_px}")
            wrote_size = True
        else:
            out.append(line)

    if in_settings:
        if not wrote_name:
            out.append(f"gtk-cursor-theme-name={theme_name}")
        if not wrote_size:
            out.append(f"gtk-cursor-theme-size={size_px}")

    ini_path.write_text("\n".join(out) + "\n", encoding="utf-8")


def _update_xresources(theme_name: str, size_px: int) -> None:
    """Merge Xcursor.theme and Xcursor.size into ~/.Xresources and live xrdb."""
    xres_path = Path.home() / ".Xresources"
    lines = xres_path.read_text(encoding="utf-8").splitlines() if xres_path.is_file() else []
    out: list[str] = []
    wrote_theme = False
    wrote_size = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("Xcursor.theme:"):
            out.append(f"Xcursor.theme: {theme_name}")
            wrote_theme = True
        elif stripped.startswith("Xcursor.size:"):
            out.append(f"Xcursor.size: {size_px}")
            wrote_size = True
        else:
            out.append(line)
    if not wrote_theme:
        out.append(f"Xcursor.theme: {theme_name}")
    if not wrote_size:
        out.append(f"Xcursor.size: {size_px}")
    xres_path.write_text("\n".join(out) + "\n", encoding="utf-8")

    if shutil.which("xrdb") and os.environ.get("DISPLAY"):
        subprocess.run(["xrdb", "-merge", str(xres_path)], capture_output=True)


def _sync_session_env(theme_name: str, size_px: int) -> None:
    """Update activation environment so newly launched XWayland/Steam apps get the latest size."""
    pairs = [
        f"XCURSOR_THEME={theme_name}",
        f"XCURSOR_SIZE={size_px}",
        f"HYPRCURSOR_THEME={theme_name}",
        f"HYPRCURSOR_SIZE={size_px}",
    ]
    if shutil.which("systemctl"):
        subprocess.run(["systemctl", "--user", "set-environment", *pairs], capture_output=True)
    if shutil.which("dbus-update-activation-environment"):
        env = dict(os.environ)
        for p in pairs:
            k, v = p.split("=", 1)
            env[k] = v
        subprocess.run(
            ["dbus-update-activation-environment", "--systemd", "XCURSOR_THEME", "XCURSOR_SIZE", "HYPRCURSOR_THEME", "HYPRCURSOR_SIZE"],
            env=env,
            capture_output=True,
        )


def _xcursor_has_size(xcur_path: Path, target_size: int) -> bool:
    """Check whether an existing Xcursor binary already contains target_size."""
    try:
        data = xcur_path.read_bytes()
        if len(data) < 16 or data[:4] != b"Xcur":
            return False
        _, header_size, _, ntoc = struct.unpack_from("<4sIII", data, 0)
        for i in range(ntoc):
            off = header_size + i * 12
            if off + 12 > len(data):
                break
            entry_type, subtype, _ = struct.unpack_from("<III", data, off)
            if entry_type == 0xFFFD0002 and subtype == target_size:
                return True
    except Exception:
        pass
    return False


def _sync_system_cursor_config(size_px: int, bounce: bool = True) -> None:
    """Keep GTK3, GTK4, gsettings, xrdb, session env, and default Xcursor fallback synced with Cockpit-HUD."""
    default_index = (
        "[Icon Theme]\n"
        "Name=Default\n"
        "Comment=Default Cursor Theme\n"
        f"Inherits={THEME_NAME}\n"
    )
    for base in (Path.home() / ".icons/default", DATA_HOME / "icons/default"):
        base.mkdir(parents=True, exist_ok=True)
        (base / "index.theme").write_text(default_index, encoding="utf-8")

    for gtk_ini in (CONFIG_HOME / "gtk-3.0/settings.ini", CONFIG_HOME / "gtk-4.0/settings.ini"):
        _update_gtk_settings(gtk_ini, THEME_NAME, size_px)

    if shutil.which("gsettings"):
        if bounce:
            subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", "default"], capture_output=True)
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", THEME_NAME], capture_output=True)
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size_px)], capture_output=True)

    _update_xresources(THEME_NAME, size_px)
    _sync_session_env(THEME_NAME, size_px)


def build_cursor_theme(reload_hypr: bool = True, force: bool = False, style: str | None = None) -> Path | None:
    cfg_size, cfg_style, sync_colors = _read_cursor_cfg()
    chosen_style = _normalize_style(style or cfg_style)
    colors = load_palette()

    export_previews(colors, sync_colors=sync_colors)

    if not force and not sync_colors:
        return None

    shapes = _shape_specs(chosen_style, colors, sync_colors=sync_colors)

    with tempfile.TemporaryDirectory(prefix="cockpit-cursor-") as tmp_str:
        tmp = Path(tmp_str)
        hc_src = tmp / "hc_src"
        hc_out = tmp / "hc_out"
        xcur_out = tmp / "cursors"
        hc_out.mkdir(parents=True, exist_ok=True)
        xcur_out.mkdir(parents=True, exist_ok=True)

        (hc_src / "hyprcursors").mkdir(parents=True, exist_ok=True)
        (hc_src / "manifest.hl").write_text(
            f"name = {THEME_NAME}\n"
            f"description = Illustrated Quickshell cursor ({chosen_style})\n"
            "version = 3.0\n"
            "cursors_directory = hyprcursors\n",
            encoding="utf-8",
        )

        for sh in shapes:
            sdir = hc_src / "hyprcursors" / sh["name"]
            sdir.mkdir(parents=True, exist_ok=True)
            delay = int(sh.get("delay", 0))
            frames: list[Image.Image] = sh["frames"]

            meta_lines = [
                "resize_algorithm = bilinear",
                f"hotspot_x = {sh['hx']:.3f}",
                f"hotspot_y = {sh['hy']:.3f}",
            ]
            # Write crisp 64px + 128px PNGs for Hyprcursor
            for hsz in HYPR_SIZES:
                for idx, im in enumerate(frames):
                    fname = f"{sh['name']}_{hsz}_{idx}.png" if len(frames) > 1 else f"{sh['name']}_{hsz}.png"
                    im.resize((hsz, hsz), Image.Resampling.LANCZOS).save(sdir / fname, optimize=True)
                    if len(frames) > 1:
                        meta_lines.append(f"define_size = {hsz}, {fname}, {delay}")
                    else:
                        meta_lines.append(f"define_size = {hsz}, {fname}")
            for ov in sh.get("overrides", []):
                meta_lines.append(f"define_override = {ov}")
            (sdir / "meta.hl").write_text("\n".join(meta_lines) + "\n", encoding="utf-8")

            # Build multi-size Xcursor binary (standard sizes + active custom size)
            xcursor_sizes = sorted(set(XCURSOR_SIZES) | {cfg_size})
            xframes: list[tuple[int, int, int, int, bytes]] = []
            for xsz in xcursor_sizes:
                hx_px = max(0, min(xsz - 1, round(sh["hx"] * xsz)))
                hy_px = max(0, min(xsz - 1, round(sh["hy"] * xsz)))
                for im in frames:
                    scaled = im.resize((xsz, xsz), Image.Resampling.LANCZOS)
                    xframes.append((xsz, hx_px, hy_px, delay, _pil_to_xcursor_bgra(scaled)))

            target_xfile = xcur_out / sh["name"]
            _write_xcursor(xframes, target_xfile)
            for ov in sh.get("overrides", []):
                ov_link = xcur_out / ov
                if not ov_link.exists():
                    ov_link.symlink_to(sh["name"])

        subprocess.run(
            ["hyprcursor-util", "--create", str(hc_src), "--output", str(hc_out)],
            check=True,
            capture_output=True,
            text=True,
        )

        compiled_dir = hc_out / f"theme_{THEME_NAME}"
        if not compiled_dir.is_dir():
            raise RuntimeError(f"Expected compiled hyprcursor dir missing: {compiled_dir}")

        shutil.copytree(xcur_out, compiled_dir / "cursors", symlinks=True)
        (compiled_dir / "index.theme").write_text(
            f"[Icon Theme]\nName={THEME_NAME}\nComment=Illustrated Quickshell Cursor ({chosen_style})\nInherits=hicolor\n",
            encoding="utf-8",
        )

        TARGET_ICON_DIR.parent.mkdir(parents=True, exist_ok=True)
        stage_dir = TARGET_ICON_DIR.parent / f".{THEME_NAME}.staging.{os.getpid()}"
        if stage_dir.exists():
            shutil.rmtree(stage_dir)
        shutil.copytree(compiled_dir, stage_dir, symlinks=True)

        old_backup = TARGET_ICON_DIR.parent / f".{THEME_NAME}.old.{os.getpid()}"
        if TARGET_ICON_DIR.exists() or TARGET_ICON_DIR.is_symlink():
            TARGET_ICON_DIR.rename(old_backup)
        stage_dir.rename(TARGET_ICON_DIR)
        if old_backup.exists() or old_backup.is_symlink():
            shutil.rmtree(old_backup, ignore_errors=True)

        LEGACY_ICON_LINK.parent.mkdir(parents=True, exist_ok=True)
        if LEGACY_ICON_LINK.is_symlink() or LEGACY_ICON_LINK.exists():
            if LEGACY_ICON_LINK.is_symlink():
                LEGACY_ICON_LINK.unlink()
            else:
                shutil.rmtree(LEGACY_ICON_LINK, ignore_errors=True)
        LEGACY_ICON_LINK.symlink_to(TARGET_ICON_DIR)

    if reload_hypr:
        _sync_system_cursor_config(cfg_size, bounce=True)
        if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
            subprocess.run(["hyprctl", "setcursor", "default", str(cfg_size)], capture_output=True)
            subprocess.run(["hyprctl", "setcursor", THEME_NAME, str(cfg_size)], capture_output=True)

    return TARGET_ICON_DIR


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate illustrated wallpaper-synced cursor pack")
    parser.add_argument("--no-reload", action="store_true", help="Skip calling hyprctl setcursor")
    parser.add_argument("--force", action="store_true", help="Build even if themeSync is false")
    parser.add_argument("--style", default=None, help="Cursor suite (valkyrie, reaper, gremlin, nitro)")
    parser.add_argument("--sync-only", action="store_true", help="Only sync GTK/gsettings/xrdb/env (rebuild only if size missing)")
    parser.add_argument("--size", type=int, default=None, help="Override cursor size when syncing")
    args = parser.parse_args()

    if args.sync_only:
        cfg_size, cfg_style, _ = _read_cursor_cfg()
        sz = max(16, min(96, args.size if args.size is not None else cfg_size))
        left_ptr_xcur = TARGET_ICON_DIR / "cursors" / "left_ptr"
        if not _xcursor_has_size(left_ptr_xcur, sz):
            out = build_cursor_theme(reload_hypr=not args.no_reload, force=True, style=args.style or cfg_style)
            print(f"[CURSOR_OK] Rebuilt {THEME_NAME} to include {sz}px at {out}")
        else:
            _sync_system_cursor_config(sz, bounce=False)
            print(f"[CURSOR_SYNC] Synced GTK/gsettings/xrdb/env to {sz}px")
        return 0

    out = build_cursor_theme(reload_hypr=not args.no_reload, force=args.force, style=args.style)
    if out:
        _, cfg_style, sync = _read_cursor_cfg()
        print(f"[CURSOR_OK] Built {THEME_NAME} ({_normalize_style(args.style or cfg_style)}, sync={sync}) at {out}")
    else:
        print("[CURSOR_SKIPPED] themeSync disabled (previews updated)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
