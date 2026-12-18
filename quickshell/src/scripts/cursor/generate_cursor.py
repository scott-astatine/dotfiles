#!/usr/bin/env python3
"""Dynamic theme-synced Avionics Cockpit HUD cursor generator for Hyprland (Hyprcursor + Xcursor).

Reads the active Quickshell palette from theme_state.json / colors.json, renders
scalable SVG cursors + 12-frame animated radar spinners for `progress` and `wait`,
compiles native Hyprcursor `.hlc` shapes via `hyprcursor-util`, writes matching
multi-size Xcursor binaries for XWayland/GTK/Electron apps, and triggers live
`hyprctl setcursor` hot-reload when running under Hyprland.
"""

from __future__ import annotations

import argparse
import io
import json
import math
import os
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path
from typing import Iterable

from PIL import Image


STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "quickshell/user/generated"
THEME_STATE_PATH = STATE_DIR / "theme_state.json"
COLORS_JSON_PATH = STATE_DIR / "colors.json"
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "quickshell/config.json"

DATA_HOME = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
THEME_NAME = "Cockpit-HUD"
TARGET_ICON_DIR = DATA_HOME / "icons" / THEME_NAME
LEGACY_ICON_LINK = Path.home() / ".icons" / THEME_NAME
XCURSOR_SIZES = (24, 32, 48)
ANIM_FRAME_COUNT = 12
ANIM_DELAY_MS = 75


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


def load_palette() -> dict[str, str]:
    """Load semantic palette colors cleanly with vibrant neon edge contrast."""
    primary = "#e88d40"
    secondary = "#7cc4fa"
    tertiary = "#f4b978"
    bg = "#0c0f15"
    fg = "#ffffff"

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
        "primary": _mix_hex(primary, "#ffffff", 0.16),
        "primary_bright": _mix_hex(primary, "#ffffff", 0.48),
        "secondary": _mix_hex(secondary, "#ffffff", 0.22),
        "tertiary": _mix_hex(tertiary, "#ffffff", 0.28),
        "core": _mix_hex("#0a0c12", bg, 0.35),
        "halo": "#050609",
        "fg": fg,
    }


def _svg_wrap(body: str) -> str:
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">\n'
        f"{body}\n"
        "</svg>\n"
    )


def _arc_path(cx: float, cy: float, r: float, start_deg: float, sweep_deg: float) -> str:
    a0 = math.radians(start_deg)
    a1 = math.radians(start_deg + sweep_deg)
    x0, y0 = cx + r * math.cos(a0), cy + r * math.sin(a0)
    x1, y1 = cx + r * math.cos(a1), cy + r * math.sin(a1)
    large = 1 if abs(sweep_deg) > 180 else 0
    sweep = 1 if sweep_deg >= 0 else 0
    return f"M {x0:.2f},{y0:.2f} A {r:.2f},{r:.2f} 0 {large},{sweep} {x1:.2f},{y1:.2f}"


def svg_default(c: dict[str, str], scale_tail: float = 1.0) -> str:
    # Stealth chamfered delta pointer + detached trailing secondary micro-chevron
    body = f"""
  <g stroke-linejoin="round" stroke-linecap="round">
    <polygon points="8,7 51,24 35,30 29,36 22,53" fill="{c['halo']}" stroke="{c['halo']}" stroke-width="5.2" opacity="0.92"/>
    <polygon points="8,7 51,24 35,30 29,36 22,53" fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary']}" stroke-width="2.4"/>
    <line x1="11" y1="10" x2="32" y2="31" stroke="{c['primary_bright']}" stroke-width="1.3" opacity="0.75"/>
    <circle cx="10.5" cy="9.5" r="1.7" fill="{c['fg']}"/>
    <polygon points="37,37 49,41 43,43.5 41,49.5" fill="{c['halo']}" stroke="{c['halo']}" stroke-width="3.2" opacity="0.85"/>
    <polygon points="37,37 49,41 43,43.5 41,49.5" fill="{c['secondary']}" fill-opacity="0.92" stroke="{c['primary_bright']}" stroke-width="1.1"/>
  </g>"""
    return _svg_wrap(body)


def svg_pointer(c: dict[str, str]) -> str:
    # Lock-on HUD targeting chevron pointing top-left + framing diamond lock brackets
    body = f"""
  <g stroke-linejoin="round" stroke-linecap="round">
    <polygon points="10,8 42,20 29,26 24,39" fill="{c['halo']}" stroke="{c['halo']}" stroke-width="4.8" opacity="0.92"/>
    <path d="M 33,31 L 41,25 L 49,33 L 41,41 Z M 30,24 L 27,27 M 52,24 L 55,27 M 30,42 L 27,39 M 52,42 L 55,39" fill="none" stroke="{c['halo']}" stroke-width="4.2" opacity="0.90"/>
    <polygon points="10,8 42,20 29,26 24,39" fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary_bright']}" stroke-width="2.4"/>
    <circle cx="12" cy="10" r="1.8" fill="{c['fg']}"/>
    <path d="M 33,31 L 41,25 L 49,33 L 41,41 Z" fill="{c['core']}" fill-opacity="0.86" stroke="{c['secondary']}" stroke-width="2.2"/>
    <path d="M 30,24 L 27,27 M 52,24 L 55,27 M 30,42 L 27,39 M 52,42 L 55,39" stroke="{c['primary']}" stroke-width="2.0"/>
    <circle cx="41" cy="33" r="2.6" fill="{c['tertiary']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_text(c: dict[str, str]) -> str:
    # Laser caliper I-beam with chamfered top/bottom brackets
    body = f"""
  <g stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M 21,11 L 25,14 L 39,14 L 43,11 M 21,53 L 25,50 L 39,50 L 43,53 M 32,14 L 32,50 M 26,32 L 38,32" stroke="{c['halo']}" stroke-width="5.2" opacity="0.92"/>
    <path d="M 21,11 L 25,14 L 39,14 L 43,11 M 21,53 L 25,50 L 39,50 L 43,53" stroke="{c['secondary']}" stroke-width="2.4"/>
    <line x1="32" y1="14" x2="32" y2="50" stroke="{c['primary_bright']}" stroke-width="2.3"/>
    <line x1="26" y1="32" x2="38" y2="32" stroke="{c['primary']}" stroke-width="1.8"/>
    <circle cx="32" cy="32" r="2.0" fill="{c['fg']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_crosshair(c: dict[str, str]) -> str:
    body = f"""
  <g stroke-linecap="round" fill="none">
    <circle cx="32" cy="32" r="16" stroke="{c['halo']}" stroke-width="4.4" opacity="0.88"/>
    <path d="M 32,8 L 32,24 M 32,40 L 32,56 M 8,32 L 24,32 M 40,32 L 56,32" stroke="{c['halo']}" stroke-width="5.0" opacity="0.9"/>
    <circle cx="32" cy="32" r="16" stroke="{c['secondary']}" stroke-width="1.8" stroke-dasharray="8 6"/>
    <path d="M 32,8 L 32,24 M 32,40 L 32,56 M 8,32 L 24,32 M 40,32 L 56,32" stroke="{c['primary_bright']}" stroke-width="2.3"/>
    <circle cx="32" cy="32" r="2.2" fill="{c['fg']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_progress_frame(c: dict[str, str], frame_idx: int, total_frames: int) -> str:
    ang = (360.0 / total_frames) * frame_idx
    ang2 = -ang * 1.0
    cx, cy = 43.0, 44.0
    arc1 = _arc_path(cx, cy, 12.5, ang, 115)
    arc2 = _arc_path(cx, cy, 12.5, ang + 180, 115)
    arc3 = _arc_path(cx, cy, 7.2, ang2, 140)
    body = f"""
  <g stroke-linejoin="round" stroke-linecap="round">
    <polygon points="8,7 44,21 30,26 25,31 19,46" fill="{c['halo']}" stroke="{c['halo']}" stroke-width="4.6" opacity="0.92"/>
    <polygon points="8,7 44,21 30,26 25,31 19,46" fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary']}" stroke-width="2.3"/>
    <circle cx="10" cy="9" r="1.6" fill="{c['fg']}"/>
    <circle cx="{cx}" cy="{cy}" r="14.5" fill="{c['core']}" fill-opacity="0.72" stroke="{c['halo']}" stroke-width="2.4"/>
    <path d="{arc1}" fill="none" stroke="{c['primary_bright']}" stroke-width="2.5"/>
    <path d="{arc2}" fill="none" stroke="{c['primary_bright']}" stroke-width="2.5"/>
    <path d="{arc3}" fill="none" stroke="{c['secondary']}" stroke-width="2.0"/>
    <circle cx="{cx}" cy="{cy}" r="2.2" fill="{c['tertiary']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_wait_frame(c: dict[str, str], frame_idx: int, total_frames: int) -> str:
    ang = (360.0 / total_frames) * frame_idx
    ang2 = -ang
    cx, cy = 32.0, 32.0
    arc_o1 = _arc_path(cx, cy, 20.0, ang, 105)
    arc_o2 = _arc_path(cx, cy, 20.0, ang + 180, 105)
    arc_i1 = _arc_path(cx, cy, 12.5, ang2, 125)
    arc_i2 = _arc_path(cx, cy, 12.5, ang2 + 180, 125)
    pulse_r = 3.2 + 1.1 * math.sin(2.0 * math.pi * frame_idx / total_frames)
    body = f"""
  <g stroke-linecap="round" fill="none">
    <circle cx="{cx}" cy="{cy}" r="22" fill="{c['core']}" fill-opacity="0.76" stroke="{c['halo']}" stroke-width="3.2"/>
    <path d="{arc_o1}" stroke="{c['primary_bright']}" stroke-width="3.0"/>
    <path d="{arc_o2}" stroke="{c['primary_bright']}" stroke-width="3.0"/>
    <path d="{arc_i1}" stroke="{c['secondary']}" stroke-width="2.4"/>
    <path d="{arc_i2}" stroke="{c['secondary']}" stroke-width="2.4"/>
    <circle cx="{cx}" cy="{cy}" r="{pulse_r:.2f}" fill="{c['tertiary']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_fleur(c: dict[str, str]) -> str:
    body = f"""
  <g stroke-linejoin="round" stroke-linecap="round">
    <path d="M 32,7 L 39,17 L 35,17 L 35,29 L 47,29 L 47,25 L 57,32 L 47,39 L 47,35 L 35,35 L 35,47 L 39,47 L 32,57 L 25,47 L 29,47 L 29,35 L 17,35 L 17,39 L 7,32 L 17,25 L 17,29 L 29,29 L 29,17 L 25,17 Z"
          fill="{c['halo']}" stroke="{c['halo']}" stroke-width="4.5" opacity="0.92"/>
    <path d="M 32,7 L 39,17 L 35,17 L 35,29 L 47,29 L 47,25 L 57,32 L 47,39 L 47,35 L 35,35 L 35,47 L 39,47 L 32,57 L 25,47 L 29,47 L 29,35 L 17,35 L 17,39 L 7,32 L 17,25 L 17,29 L 29,29 L 29,17 L 25,17 Z"
          fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary_bright']}" stroke-width="2.1"/>
    <rect x="29" y="29" width="6" height="6" rx="1.5" fill="{c['secondary']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_grab(c: dict[str, str], closed: bool = False) -> str:
    gap = 12 if closed else 16
    l, r = 32 - gap, 32 + gap
    arm = 8
    body = f"""
  <g stroke-linecap="round" stroke-linejoin="round" fill="none">
    <path d="M {l},{l+arm} L {l},{l} L {l+arm},{l} M {r-arm},{l} L {r},{l} L {r},{l+arm} M {l},{r-arm} L {l},{r} L {l+arm},{r} M {r-arm},{r} L {r},{r} L {r},{r-arm}"
          stroke="{c['halo']}" stroke-width="5.6" opacity="0.92"/>
    <path d="M {l},{l+arm} L {l},{l} L {l+arm},{l} M {r-arm},{l} L {r},{l} L {r},{l+arm} M {l},{r-arm} L {l},{r} L {l+arm},{r} M {r-arm},{r} L {r},{r} L {r},{r-arm}"
          stroke="{c['primary_bright'] if closed else c['primary']}" stroke-width="2.8"/>
    <polygon points="32,25 39,32 32,39 25,32" fill="{c['secondary'] if closed else c['core']}" stroke="{c['secondary']}" stroke-width="2.0"/>
  </g>"""
    return _svg_wrap(body)


def svg_resize(c: dict[str, str], angle_deg: float) -> str:
    body = f"""
  <g transform="rotate({angle_deg}, 32, 32)" stroke-linejoin="round" stroke-linecap="round">
    <path d="M 8,32 L 19,23 L 19,29 L 45,29 L 45,23 L 56,32 L 45,41 L 45,35 L 19,35 L 19,41 Z"
          fill="{c['halo']}" stroke="{c['halo']}" stroke-width="4.5" opacity="0.92"/>
    <path d="M 8,32 L 19,23 L 19,29 L 45,29 L 45,23 L 56,32 L 45,41 L 45,35 L 19,35 L 19,41 Z"
          fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary_bright']}" stroke-width="2.2"/>
    <circle cx="32" cy="32" r="2.2" fill="{c['secondary']}"/>
  </g>"""
    return _svg_wrap(body)


def svg_not_allowed(c: dict[str, str]) -> str:
    body = f"""
  <g stroke-linecap="round" stroke-linejoin="round">
    <circle cx="32" cy="32" r="18" fill="{c['core']}" fill-opacity="0.90" stroke="{c['halo']}" stroke-width="5.2"/>
    <circle cx="32" cy="32" r="18" fill="none" stroke="#ff6b6b" stroke-width="2.6"/>
    <line x1="20" y1="20" x2="44" y2="44" stroke="#ff8a8a" stroke-width="2.8"/>
  </g>"""
    return _svg_wrap(body)


def svg_help(c: dict[str, str]) -> str:
    body = f"""
  <g stroke-linejoin="round" stroke-linecap="round">
    <polygon points="8,7 44,21 30,26 25,31 19,46" fill="{c['halo']}" stroke="{c['halo']}" stroke-width="4.6" opacity="0.92"/>
    <polygon points="8,7 44,21 30,26 25,31 19,46" fill="{c['core']}" fill-opacity="0.94" stroke="{c['primary']}" stroke-width="2.3"/>
    <circle cx="44" cy="44" r="12" fill="{c['core']}" fill-opacity="0.94" stroke="{c['secondary']}" stroke-width="2.2"/>
    <text x="44" y="49" text-anchor="middle" font-family="monospace" font-size="16" font-weight="bold" fill="{c['primary_bright']}">?</text>
  </g>"""
    return _svg_wrap(body)


def _shape_specs(c: dict[str, str]) -> list[dict]:
    return [
        {
            "name": "left_ptr",
            "hx": 0.14, "hy": 0.12,
            "frames": [svg_default(c)],
            "overrides": ["default", "arrow", "top_left_arrow", "left-arrow"],
        },
        {
            "name": "pointer",
            "hx": 0.18, "hy": 0.14,
            "frames": [svg_pointer(c)],
            "overrides": ["hand", "hand1", "hand2", "pointing_hand"],
        },
        {
            "name": "text",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_text(c)],
            "overrides": ["xterm", "ibeam", "vertical-text"],
        },
        {
            "name": "crosshair",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_crosshair(c)],
            "overrides": ["cross", "tcross", "plus", "cell", "color-picker"],
        },
        {
            "name": "progress",
            "hx": 0.14, "hy": 0.12,
            "frames": [svg_progress_frame(c, i, ANIM_FRAME_COUNT) for i in range(ANIM_FRAME_COUNT)],
            "delay": ANIM_DELAY_MS,
            "overrides": ["left_ptr_watch", "half-busy"],
        },
        {
            "name": "wait",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_wait_frame(c, i, ANIM_FRAME_COUNT) for i in range(ANIM_FRAME_COUNT)],
            "delay": ANIM_DELAY_MS,
            "overrides": ["watch"],
        },
        {
            "name": "move",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_fleur(c)],
            "overrides": ["fleur", "all-scroll", "size_all"],
        },
        {
            "name": "grab",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_grab(c, closed=False)],
            "overrides": ["openhand", "hand3"],
        },
        {
            "name": "grabbing",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_grab(c, closed=True)],
            "overrides": ["closedhand", "dnd-move", "dnd-none", "dnd-copy", "dnd-link"],
        },
        {
            "name": "ew-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_resize(c, 0)],
            "overrides": ["sb_h_double_arrow", "h_double_arrow", "col-resize", "e-resize", "w-resize", "left_side", "right_side", "size_hor"],
        },
        {
            "name": "ns-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_resize(c, 90)],
            "overrides": ["sb_v_double_arrow", "v_double_arrow", "row-resize", "n-resize", "s-resize", "top_side", "bottom_side", "size_ver"],
        },
        {
            "name": "nwse-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_resize(c, 45)],
            "overrides": ["bd_double_arrow", "size_fdiag", "nw-resize", "se-resize", "top_left_corner", "bottom_right_corner"],
        },
        {
            "name": "nesw-resize",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_resize(c, -45)],
            "overrides": ["fd_double_arrow", "size_bdiag", "ne-resize", "sw-resize", "top_right_corner", "bottom_left_corner"],
        },
        {
            "name": "not-allowed",
            "hx": 0.50, "hy": 0.50,
            "frames": [svg_not_allowed(c)],
            "overrides": ["crossed_circle", "no-drop"],
        },
        {
            "name": "help",
            "hx": 0.14, "hy": 0.12,
            "frames": [svg_help(c)],
            "overrides": ["question_arrow", "whats_this"],
        },
    ]


def _render_svg_rgba(svg_text: str, size: int) -> bytes:
    """Render SVG into premultiplied BGRA bytes suitable for Xcursor."""
    proc = subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), "-f", "png", "-"],
        input=svg_text.encode("utf-8"),
        capture_output=True,
        check=True,
    )
    im = Image.open(io.BytesIO(proc.stdout)).convert("RGBA")
    r, g, b, a = im.split()
    # Xcursor expects premultiplied ARGB32 in little-endian (= B, G, R, A byte order)
    # PIL returns un-premultiplied RGBA; premultiply cleanly
    import numpy as np
    arr = np.asarray(im, dtype=np.uint16)
    alpha = arr[..., 3:4]
    rgb = (arr[..., :3] * alpha + 127) // 255
    bgra = np.concatenate([rgb[..., 2:3], rgb[..., 1:2], rgb[..., 0:1], alpha], axis=-1).astype(np.uint8)
    return bgra.tobytes()


def _write_xcursor(frames_by_size: list[tuple[int, int, int, int, bytes]], out_path: Path) -> None:
    """Write standard Xcursor binary (`Xcur` magic) for multi-size / animated images."""
    # frames_by_size: [(nominal_size, hx_px, hy_px, delay_ms, bgra_bytes), ...]
    n = len(frames_by_size)
    header_size = 16
    toc_entry_size = 12
    img_header_size = 36
    # Version 1.0 = 0x10000
    toc_bytes = bytearray()
    img_bytes = bytearray()
    offset = header_size + n * toc_entry_size

    for nom_size, hx, hy, delay_ms, bgra in frames_by_size:
        # TOC: type=0xfffd0002 (image), subtype=nom_size, position=offset
        toc_bytes += struct.pack("<III", 0xFFFD0002, nom_size, offset)
        # Image chunk header (36 bytes): size=36, type=0xfffd0002, subtype=nom_size, version=1,
        # width, height, xhot, yhot, delay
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


def _desired_cursor_size() -> int:
    try:
        cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        sz = int((((cfg.get("appearance") or {}).get("cursor") or {}).get("size")) or 48)
        return max(16, min(96, sz))
    except Exception:
        return 48


def _cursor_sync_enabled() -> bool:
    try:
        cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        cur = ((cfg.get("appearance") or {}).get("cursor") or {})
        if "themeSync" in cur:
            return bool(cur["themeSync"])
    except Exception:
        pass
    return True


def build_cursor_theme(reload_hypr: bool = True, force: bool = False) -> Path | None:
    if not force and not _cursor_sync_enabled():
        return None

    colors = load_palette()
    shapes = _shape_specs(colors)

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
            "description = Dynamic Quickshell-themed Avionics Cockpit HUD cursor\n"
            "version = 1.0\n"
            "cursors_directory = hyprcursors\n",
            encoding="utf-8",
        )

        # Render SVG cache across sizes to avoid redundant rsvg-convert calls for static/shared frames
        svg_cache: dict[tuple[str, int], bytes] = {}
        for sh in shapes:
            sdir = hc_src / "hyprcursors" / sh["name"]
            sdir.mkdir(parents=True, exist_ok=True)
            delay = int(sh.get("delay", 0))

            meta_lines = [
                "resize_algorithm = none",
                f"hotspot_x = {sh['hx']:.2f}",
                f"hotspot_y = {sh['hy']:.2f}",
            ]
            for idx, svg_txt in enumerate(sh["frames"]):
                fname = f"{sh['name']}_{idx}.svg" if len(sh["frames"]) > 1 else f"{sh['name']}.svg"
                (sdir / fname).write_text(svg_txt, encoding="utf-8")
                if len(sh["frames"]) > 1:
                    meta_lines.append(f"define_size = 0, {fname}, {delay}")
                else:
                    meta_lines.append(f"define_size = 0, {fname}")
            for ov in sh.get("overrides", []):
                meta_lines.append(f"define_override = {ov}")
            (sdir / "meta.hl").write_text("\n".join(meta_lines) + "\n", encoding="utf-8")

            # Build multi-size Xcursor binary
            xframes: list[tuple[int, int, int, int, bytes]] = []
            for sz in XCURSOR_SIZES:
                hx_px = max(0, min(sz - 1, round(sh["hx"] * sz)))
                hy_px = max(0, min(sz - 1, round(sh["hy"] * sz)))
                for svg_txt in sh["frames"]:
                    key = (svg_txt, sz)
                    if key not in svg_cache:
                        svg_cache[key] = _render_svg_rgba(svg_txt, sz)
                    xframes.append((sz, hx_px, hy_px, delay, svg_cache[key]))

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
            f"[Icon Theme]\nName={THEME_NAME}\nComment=Dynamic Quickshell-themed Cockpit HUD Cursor\nInherits=hicolor\n",
            encoding="utf-8",
        )

        # Atomic install swap into ~/.local/share/icons/Cockpit-HUD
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

        # Maintain ~/.icons/Cockpit-HUD symlink for legacy Xcursor consumers
        LEGACY_ICON_LINK.parent.mkdir(parents=True, exist_ok=True)
        if LEGACY_ICON_LINK.is_symlink() or LEGACY_ICON_LINK.exists():
            if LEGACY_ICON_LINK.is_symlink():
                LEGACY_ICON_LINK.unlink()
            else:
                shutil.rmtree(LEGACY_ICON_LINK, ignore_errors=True)
        LEGACY_ICON_LINK.symlink_to(TARGET_ICON_DIR)

    if reload_hypr and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        sz = _desired_cursor_size()
        # Brief bounce to default forces Hyprcursor to purge cached textures for Cockpit-HUD
        subprocess.run(["hyprctl", "setcursor", "default", str(sz)], capture_output=True)
        subprocess.run(["hyprctl", "setcursor", THEME_NAME, str(sz)], capture_output=True)

    return TARGET_ICON_DIR


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate theme-synced Cockpit-HUD cursor")
    parser.add_argument("--no-reload", action="store_true", help="Skip calling hyprctl setcursor")
    parser.add_argument("--force", action="store_true", help="Build even if appearance.cursor.themeSync is false")
    args = parser.parse_args()

    out = build_cursor_theme(reload_hypr=not args.no_reload, force=args.force)
    if out:
        print(f"[CURSOR_OK] Built {THEME_NAME} at {out}")
    else:
        print("[CURSOR_SKIPPED] themeSync disabled")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
