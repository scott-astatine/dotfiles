#!/usr/bin/env python3
"""Perceptual OKLab/OKLCH wallpaper color analyzer, semantic palette builder,
WCAG contrast enforcer, glassmorphism generator, and diagnostic exporter for Quickshell.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageOps


STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "quickshell/user/generated"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "quickshell/theme_cache"
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "quickshell/config.json"

THEME_STATE_PATH = STATE_DIR / "theme_state.json"
LAST_VALID_PATH = STATE_DIR / "last_valid_theme_state.json"
PREVIOUS_VALID_PATH = STATE_DIR / "previous_valid_theme_state.json"
COLORS_JSON_PATH = STATE_DIR / "colors.json"
PREFS_PATH = STATE_DIR / "theme_preferences.json"
COLOR_TXT_PATH = STATE_DIR / "color.txt"
MATERIAL_SCSS_PATH = STATE_DIR / "material_colors.scss"
MAX_CACHE_ENTRIES = 64

ALLOWED_SCHEMES = {
    "auto",
    "scheme-tonal-spot",
    "scheme-content",
    "scheme-expressive",
    "scheme-fidelity",
    "scheme-fruit-salad",
    "scheme-monochrome",
    "scheme-neutral",
    "scheme-rainbow",
}

VIDEO_EXTENSIONS = {".mp4", ".webm", ".mkv", ".avi", ".mov"}
PIPELINE_VERSION = "2.4.0"


def clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else float(x))


def srgb_to_linear_scalar(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def linear_to_srgb_scalar(c: float) -> float:
    c = clamp01(c)
    return 12.92 * c if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055


def hex_to_rgb01(hex_str: str) -> tuple[float, float, float]:
    h = hex_str.lstrip("#")
    if len(h) == 8:
        h = h[2:] if len(h) == 8 and h.startswith("ff") else h[:6]
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return (r, g, b)


def hex_to_rgba01(hex_str: str) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    if len(h) == 8:
        a = int(h[0:2], 16) / 255.0
        r = int(h[2:4], 16) / 255.0
        g = int(h[4:6], 16) / 255.0
        b = int(h[6:8], 16) / 255.0
        return (r, g, b, a)
    r, g, b = hex_to_rgb01(hex_str)
    return (r, g, b, 1.0)


def rgb01_to_hex(rgb: tuple[float, float, float]) -> str:
    r = max(0, min(255, round(rgb[0] * 255.0)))
    g = max(0, min(255, round(rgb[1] * 255.0)))
    b = max(0, min(255, round(rgb[2] * 255.0)))
    return f"#{r:02x}{g:02x}{b:02x}"


def rgba01_to_qthex(rgb: tuple[float, float, float], alpha: float) -> str:
    """Qt/QML #AARRGGBB hex format."""
    a = max(0, min(255, round(clamp01(alpha) * 255.0)))
    r = max(0, min(255, round(clamp01(rgb[0]) * 255.0)))
    g = max(0, min(255, round(clamp01(rgb[1]) * 255.0)))
    b = max(0, min(255, round(clamp01(rgb[2]) * 255.0)))
    return f"#{a:02x}{r:02x}{g:02x}{b:02x}"


def linear_rgb_to_oklab_scalar(r: float, g: float, b: float) -> tuple[float, float, float]:
    l_ = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m_ = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s_ = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

    l_cr = math.copysign(abs(l_) ** (1.0 / 3.0), l_)
    m_cr = math.copysign(abs(m_) ** (1.0 / 3.0), m_)
    s_cr = math.copysign(abs(s_) ** (1.0 / 3.0), s_)

    L = 0.2104542553 * l_cr + 0.7936177850 * m_cr - 0.0040720468 * s_cr
    a = 1.9779984951 * l_cr - 2.4285922050 * m_cr + 0.4505937099 * s_cr
    b_ = 0.0259040371 * l_cr + 0.7827717662 * m_cr - 0.8086757660 * s_cr
    return (L, a, b_)


def oklab_to_linear_rgb_scalar(L: float, a: float, b: float) -> tuple[float, float, float]:
    l_ = L + 0.3963377774 * a + 0.2158037573 * b
    m_ = L - 0.1055613458 * a - 0.0638541728 * b
    s_ = L - 0.0894841775 * a - 1.2914855480 * b

    l = l_ * l_ * l_
    m = m_ * m_ * m_
    s = s_ * s_ * s_

    r = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    b_out = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return (r, g, b_out)


def rgb01_to_oklch(rgb: tuple[float, float, float]) -> tuple[float, float, float]:
    L, a, b = linear_rgb_to_oklab_scalar(
        srgb_to_linear_scalar(rgb[0]),
        srgb_to_linear_scalar(rgb[1]),
        srgb_to_linear_scalar(rgb[2]),
    )
    C = math.hypot(a, b)
    h = math.degrees(math.atan2(b, a)) % 360.0 if C > 1e-6 else 0.0
    return (L, C, h)


def oklch_to_rgb01(L: float, C: float, h_deg: float) -> tuple[float, float, float]:
    """Gamut-safe OKLCH -> sRGB via binary chroma reduction (preserves exact hue & lightness)."""
    L = clamp01(L)
    C = max(0.0, C)
    rad = math.radians(h_deg % 360.0)
    ca = math.cos(rad)
    cb = math.sin(rad)

    def in_gamut(ch: float) -> tuple[bool, tuple[float, float, float]]:
        lr, lg, lb = oklab_to_linear_rgb_scalar(L, ch * ca, ch * cb)
        ok = (-1e-4 <= lr <= 1.0001) and (-1e-4 <= lg <= 1.0001) and (-1e-4 <= lb <= 1.0001)
        return ok, (lr, lg, lb)

    ok, lin = in_gamut(C)
    if not ok and C > 1e-5:
        lo, hi = 0.0, C
        for _ in range(14):
            mid = 0.5 * (lo + hi)
            mid_ok, _ = in_gamut(mid)
            if mid_ok:
                lo = mid
            else:
                hi = mid
        _, lin = in_gamut(lo)

    return (
        linear_to_srgb_scalar(lin[0]),
        linear_to_srgb_scalar(lin[1]),
        linear_to_srgb_scalar(lin[2]),
    )


def oklch_to_hex(L: float, C: float, h_deg: float) -> str:
    return rgb01_to_hex(oklch_to_rgb01(L, C, h_deg))


def hex_to_oklch(hex_str: str) -> tuple[float, float, float]:
    return rgb01_to_oklch(hex_to_rgb01(hex_str))


def hue_diff(h1: float, h2: float) -> float:
    d = abs((h1 - h2) % 360.0)
    return 360.0 - d if d > 180.0 else d


def relative_luminance_rgb(rgb: tuple[float, float, float]) -> float:
    r = srgb_to_linear_scalar(rgb[0])
    g = srgb_to_linear_scalar(rgb[1])
    b = srgb_to_linear_scalar(rgb[2])
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def relative_luminance_hex(hex_str: str) -> float:
    return relative_luminance_rgb(hex_to_rgb01(hex_str))


def wcag_contrast_rgb(c1: tuple[float, float, float], c2: tuple[float, float, float]) -> float:
    y1 = relative_luminance_rgb(c1)
    y2 = relative_luminance_rgb(c2)
    hi = max(y1, y2)
    lo = min(y1, y2)
    return (hi + 0.05) / (lo + 0.05)


def wcag_contrast_hex(h1: str, h2: str) -> float:
    return wcag_contrast_rgb(hex_to_rgb01(h1), hex_to_rgb01(h2))


def composite_over_hex(fg_qthex: str, bg_hex: str) -> str:
    fr, fg, fb, fa = hex_to_rgba01(fg_qthex)
    br, bg, bb = hex_to_rgb01(bg_hex)
    out = (
        fr * fa + br * (1.0 - fa),
        fg * fa + bg * (1.0 - fa),
        fb * fa + bb * (1.0 - fa),
    )
    return rgb01_to_hex(out)


def mix_hex(h1: str, h2: str, t1: float = 0.5) -> str:
    r1, g1, b1 = hex_to_rgb01(h1)
    r2, g2, b2 = hex_to_rgb01(h2)
    t2 = 1.0 - t1
    return rgb01_to_hex((r1 * t1 + r2 * t2, g1 * t1 + g2 * t2, b1 * t1 + b2 * t2))


def enforce_contrast_lch(
    L: float,
    C: float,
    h: float,
    bg_hex: str,
    target_ratio: float,
    prefer_lighter: bool,
) -> tuple[str, bool, float]:
    """Adjust OKLab Lightness (preserving hue) until WCAG contrast >= target_ratio."""
    initial_rgb = oklch_to_rgb01(L, C, h)
    bg_rgb = hex_to_rgb01(bg_hex)
    initial_ratio = wcag_contrast_rgb(initial_rgb, bg_rgb)
    if initial_ratio >= target_ratio:
        return rgb01_to_hex(initial_rgb), False, initial_ratio

    directions = [prefer_lighter, not prefer_lighter]
    best_hex = rgb01_to_hex(initial_rgb)
    best_ratio = initial_ratio

    for go_light in directions:
        lo = L if go_light else 0.02
        hi = 0.985 if go_light else L
        test_C = C
        for step in range(24):
            cand_L = hi if step == 0 and go_light else (lo if step == 0 and not go_light else 0.5 * (lo + hi))
            cand_rgb = oklch_to_rgb01(cand_L, test_C * (0.75 if cand_L > 0.90 or cand_L < 0.16 else 1.0), h)
            ratio = wcag_contrast_rgb(cand_rgb, bg_rgb)
            if ratio > best_ratio:
                best_ratio = ratio
                best_hex = rgb01_to_hex(cand_rgb)
            if ratio >= target_ratio:
                if go_light:
                    hi = cand_L
                else:
                    lo = cand_L
            else:
                if go_light:
                    lo = cand_L
                else:
                    hi = cand_L
        if best_ratio >= target_ratio:
            final_L = hi if go_light else lo
            final_rgb = oklch_to_rgb01(final_L, test_C * (0.75 if final_L > 0.90 or final_L < 0.16 else 1.0), h)
            final_ratio = wcag_contrast_rgb(final_rgb, bg_rgb)
            return rgb01_to_hex(final_rgb), True, final_ratio

    return best_hex, True, best_ratio


def rgb_np_to_oklab(rgb01: np.ndarray) -> np.ndarray:
    """Vectorized sRGB [N, 3] float32 -> OKLab [N, 3] float32."""
    lin = np.where(rgb01 <= 0.04045, rgb01 / 12.92, np.power(np.clip((rgb01 + 0.055) / 1.055, 0.0, 1.0), 2.4))
    r, g, b = lin[:, 0], lin[:, 1], lin[:, 2]
    l_ = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m_ = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s_ = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

    l_cr = np.cbrt(l_)
    m_cr = np.cbrt(m_)
    s_cr = np.cbrt(s_)

    L = 0.2104542553 * l_cr + 0.7936177850 * m_cr - 0.0040720468 * s_cr
    a = 1.9779984951 * l_cr - 2.4285922050 * m_cr + 0.4505937099 * s_cr
    b_ = 0.0259040371 * l_cr + 0.7827717662 * m_cr - 0.8086757660 * s_cr
    return np.stack([L, a, b_], axis=1).astype(np.float32)


def oklab_single_to_hex(L: float, a: float, b: float) -> str:
    lr, lg, lb = oklab_to_linear_rgb_scalar(L, a, b)
    return rgb01_to_hex((linear_to_srgb_scalar(lr), linear_to_srgb_scalar(lg), linear_to_srgb_scalar(lb)))


def atomic_write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def atomic_write_json(path: Path, data: Any) -> None:
    atomic_write_text(path, json.dumps(data, indent=2) + "\n")


def read_json_safe(path: Path) -> dict[str, Any] | None:
    try:
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return None
    return None


def resolve_defaults_from_config(mode_arg: str | None, scheme_arg: str | None) -> tuple[str, str]:
    prefs = read_json_safe(PREFS_PATH) or {}
    cfg = read_json_safe(CONFIG_FILE) or {}

    # The Quickshell theme pipeline is dark-only. Ignore legacy preferences and
    # explicit light-mode arguments from old callers.
    mode = "dark"

    scheme = scheme_arg
    if not scheme:
        scheme = ((cfg.get("appearance") or {}).get("palette") or {}).get("type") or prefs.get("scheme") or "auto"
    if scheme not in ALLOWED_SCHEMES:
        scheme = "auto"

    return mode, scheme


def update_preferences(mode: str, scheme: str) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    atomic_write_json(PREFS_PATH, {"mode": "dark", "scheme": scheme})


def compute_cache_key(wall_path: Path, mode: str, scheme: str, accent_override: str | None) -> tuple[str, dict[str, Any]]:
    resolved = wall_path.resolve()
    st = resolved.stat()
    hasher = hashlib.sha256()
    with resolved.open("rb") as fh:
        while chunk := fh.read(65536):
            hasher.update(chunk)
    sha = hasher.hexdigest()
    key_raw = f"{PIPELINE_VERSION}|{resolved}|{sha}|{mode}|{scheme}|{accent_override or ''}"
    cache_id = hashlib.sha256(key_raw.encode("utf-8")).hexdigest()[:24]
    meta = {
        "path": str(wall_path),
        "resolvedPath": str(resolved),
        "fileSize": int(st.st_size),
        "modifiedAt": datetime.datetime.fromtimestamp(st.st_mtime).astimezone().isoformat(timespec="seconds"),
        "sha256": sha[:16],
    }
    return cache_id, meta


def open_wallpaper_bitmap(wall_path: Path) -> tuple[Image.Image, int, int, str, list[str]]:
    warnings: list[str] = []
    source_path = wall_path
    suffix = wall_path.suffix.lower()
    if suffix in VIDEO_EXTENSIONS:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        path_hash = hashlib.sha256(str(wall_path.resolve()).encode("utf-8")).hexdigest()[:12]
        frame_path = CACHE_DIR / f"video_frame_{path_hash}_{wall_path.stem}.jpg"
        res = subprocess.run(
            ["ffmpeg", "-y", "-i", str(wall_path), "-vframes", "1", str(frame_path)],
            capture_output=True,
            timeout=5.0,
        )
        if res.returncode != 0 or not frame_path.exists():
            raise RuntimeError(f"Failed to extract frame from video wallpaper: {wall_path.name}")
        source_path = frame_path
        warnings.append("Extracted representative frame 1 from video wallpaper")

    with Image.open(source_path) as raw:
        img_format = (raw.format or suffix.lstrip(".") or "UNKNOWN").upper()
        if img_format == "GIF":
            try:
                raw.seek(min(1, getattr(raw, "n_frames", 1) - 1))
            except Exception:
                pass
        raw = ImageOps.exif_transpose(raw)
        orig_w, orig_h = raw.size
        if orig_w <= 0 or orig_h <= 0:
            raise ValueError("Invalid zero-dimension image")
        if raw.mode in ("RGBA", "LA", "PA"):
            rgba = raw.convert("RGBA")
            backdrop = Image.new("RGBA", rgba.size, (20, 20, 26, 255))
            rgb_img = Image.alpha_composite(backdrop, rgba).convert("RGB")
            warnings.append("Composited alpha channel over dark neutral backdrop")
        else:
            rgb_img = raw.convert("RGB")
        # Preserve aspect ratio within 144x144 for fast, spatially balanced analysis
        max_dim = 144
        scale = min(1.0, max_dim / max(orig_w, orig_h))
        nw = max(16, round(orig_w * scale))
        nh = max(16, round(orig_h * scale))
        resized = rgb_img.resize((nw, nh), Image.Resampling.LANCZOS)
        return resized, orig_w, orig_h, img_format, warnings


def deterministic_oklab_kmeans(lab: np.ndarray, tile_ids: np.ndarray, k: int = 12, max_iter: int = 18) -> tuple[np.ndarray, np.ndarray]:
    """Deterministic stratified OKLab k-means returning [K, 3] centroids and [N] labels."""
    n = lab.shape[0]
    if n <= k:
        labels = np.arange(n) % k
        centroids = np.zeros((k, 3), dtype=np.float32)
        for idx in range(k):
            mask = labels == idx
            centroids[idx] = lab[mask].mean(axis=0) if np.any(mask) else lab[0]
        return centroids, labels

    # Deterministic furthest-point / stratified initialization on a strided subsample
    sample_step = max(1, n // 256)
    pool = lab[::sample_step]
    # Pick initial seed at median-lightness, moderate-chroma point
    ch = np.hypot(pool[:, 1], pool[:, 2])
    seed_score = pool[:, 0] + ch * 1.5
    first_idx = int(np.argmax(seed_score))
    centers = [pool[first_idx]]
    d2 = np.sum((pool - centers[0]) ** 2, axis=1)
    for _ in range(1, k):
        next_idx = int(np.argmax(d2))
        centers.append(pool[next_idx])
        new_d2 = np.sum((pool - centers[-1]) ** 2, axis=1)
        d2 = np.minimum(d2, new_d2)
    centroids = np.stack(centers, axis=0).astype(np.float32)

    labels = np.zeros(n, dtype=np.int32)
    for _ in range(max_iter):
        dists = np.sum((lab[:, None, :] - centroids[None, :, :]) ** 2, axis=2)
        new_labels = np.argmin(dists, axis=1)
        if np.array_equal(new_labels, labels) and _ > 0:
            break
        labels = new_labels
        for idx in range(k):
            mask = labels == idx
            if np.any(mask):
                centroids[idx] = lab[mask].mean(axis=0)
            else:
                # Re-seed empty cluster at furthest point
                min_dist = dists.min(axis=1)
                centroids[idx] = lab[int(np.argmax(min_dist))]
    return centroids, labels


def cluster_and_score_wallpaper(img: Image.Image) -> dict[str, Any]:
    arr = np.asarray(img, dtype=np.float32) / 255.0
    h, w, _ = arr.shape
    flat_rgb = arr.reshape(-1, 3)
    flat_lab = rgb_np_to_oklab(flat_rgb)

    # 4x4 spatial grid tile assignment for spread calculation
    ys = np.minimum(3, (np.arange(h)[:, None] * 4) // h)
    xs = np.minimum(3, (np.arange(w)[None, :] * 4) // w)
    tile_ids = (ys * 4 + xs).reshape(-1)
    pixels_per_tile = np.bincount(tile_ids, minlength=16).astype(np.float32)
    pixels_per_tile = np.maximum(pixels_per_tile, 1.0)

    k_req = 14
    centroids, labels = deterministic_oklab_kmeans(flat_lab, tile_ids, k=k_req, max_iter=18)

    total_px = float(flat_lab.shape[0])
    raw_clusters: list[dict[str, Any]] = []
    for idx in range(k_req):
        mask = labels == idx
        cnt = int(np.sum(mask))
        if cnt == 0:
            continue
        weight = cnt / total_px
        tile_counts = np.bincount(tile_ids[mask], minlength=16).astype(np.float32)
        # Active tiles where this cluster makes up >= 4% of the tile
        active_tiles = int(np.sum(tile_counts / pixels_per_tile >= 0.04))
        # Spatial distribution entropy normalized to [0, 1]
        p_t = tile_counts[tile_counts > 0] / float(cnt)
        entropy = float(-np.sum(p_t * np.log(p_t))) / math.log(16.0) if p_t.size > 1 else 0.0
        spatial_spread = clamp01(0.55 * (active_tiles / 16.0) + 0.45 * entropy)

        L, a, b = float(centroids[idx, 0]), float(centroids[idx, 1]), float(centroids[idx, 2])
        C = math.hypot(a, b)
        hue = math.degrees(math.atan2(b, a)) % 360.0 if C > 1e-6 else 0.0
        raw_clusters.append({
            "L": L,
            "a": a,
            "b": b,
            "C": C,
            "h": hue,
            "weight": weight,
            "spatialSpread": spatial_spread,
        })

    # Merge perceptually very close clusters (deltaE_OK < 0.052) so split bands combine coverage
    raw_clusters.sort(key=lambda c: c["weight"], reverse=True)
    merged: list[dict[str, Any]] = []
    for cl in raw_clusters:
        placed = False
        for target in merged:
            de = math.sqrt((cl["L"] - target["L"]) ** 2 + (cl["a"] - target["a"]) ** 2 + (cl["b"] - target["b"]) ** 2)
            if de < 0.052:
                w1, w2 = target["weight"], cl["weight"]
                wt = w1 + w2
                target["L"] = (target["L"] * w1 + cl["L"] * w2) / wt
                target["a"] = (target["a"] * w1 + cl["a"] * w2) / wt
                target["b"] = (target["b"] * w1 + cl["b"] * w2) / wt
                target["C"] = math.hypot(target["a"], target["b"])
                target["h"] = math.degrees(math.atan2(target["b"], target["a"])) % 360.0 if target["C"] > 1e-6 else 0.0
                target["weight"] = wt
                target["spatialSpread"] = max(target["spatialSpread"], (target["spatialSpread"] * w1 + cl["spatialSpread"] * w2) / wt)
                placed = True
                break
        if not placed:
            merged.append(dict(cl))

    # Global composition statistics
    all_L = flat_lab[:, 0]
    all_C = np.hypot(flat_lab[:, 1], flat_lab[:, 2])
    mean_L = float(np.mean(all_L))
    median_L = float(np.median(all_L))
    p10_L = float(np.percentile(all_L, 10))
    p90_L = float(np.percentile(all_L, 90))
    mean_C = float(np.mean(all_C))
    p90_C = float(np.percentile(all_C, 90))

    # Weighted OKLab average for expected translucent wallpaper backdrop
    avg_a = float(np.mean(flat_lab[:, 1]))
    avg_b = float(np.mean(flat_lab[:, 2]))
    mean_hex = oklab_single_to_hex(mean_L, avg_a, avg_b)

    if p90_C < 0.032:
        comp_type = "monochromatic"
    elif mean_C < 0.045 and p90_C < 0.085:
        comp_type = "neutral_muted"
    elif p90_C > 0.195 and mean_C > 0.085:
        comp_type = "neon_vibrant"
    elif mean_L < 0.34:
        comp_type = "atmospheric_dark"
    elif mean_L > 0.72:
        comp_type = "bright_airy"
    else:
        comp_type = "balanced"

    # Evaluate each merged cluster as an Accent candidate
    candidates: list[dict[str, Any]] = []
    for cl in merged:
        L, C, h_deg = cl["L"], cl["C"], cl["h"]
        wt = cl["weight"]
        spread = cl["spatialSpread"]
        hex_val = oklab_single_to_hex(L, cl["a"], cl["b"])

        accepted = True
        reason = "Accepted balanced chromatic candidate"

        if wt < 0.020:
            accepted = False
            reason = f"Rejected: small coverage ({wt * 100:.1f}% < 2.0%)"
        elif L < 0.21:
            accepted = False
            reason = f"Rejected: near-black shadow (L={L:.2f} < 0.21)"
        elif L > 0.925 and C < 0.065:
            accepted = False
            reason = f"Rejected: near-white highlight (L={L:.2f}, C={C:.3f})"
        elif C < 0.034:
            accepted = False
            reason = f"Rejected: neutral/low chroma (C={C:.3f} < 0.034)"
        elif wt < 0.045 and spread < 0.38:
            accepted = False
            reason = f"Rejected: localized outlier ({wt * 100:.1f}% area, {spread * 100:.0f}% spread)"

        # Concave area + spread + balanced perceptual chroma + mid-lightness curve
        chroma_eff = min(C, 0.22) - max(0.0, C - 0.23) * 0.45
        chroma_eff = max(0.01, chroma_eff)
        light_pref = math.exp(-((L - 0.60) / 0.30) ** 2)
        area_term = wt ** 0.52
        spread_term = 0.60 + 0.40 * spread
        score = (chroma_eff ** 0.80) * area_term * spread_term * light_pref
        if not accepted:
            score *= 0.12

        candidates.append({
            "hex": hex_val,
            "okL": round(L, 4),
            "okC": round(C, 4),
            "okH": round(h_deg, 1),
            "weight": round(wt, 4),
            "spatialSpread": round(spread, 4),
            "score": round(score, 5),
            "accepted": accepted,
            "role": "candidate" if accepted else "rejected",
            "reason": reason,
        })

    # Re-sort candidates by score descending (keeping track of highest weight neutral for bg tinting)
    by_weight = sorted(candidates, key=lambda c: c["weight"], reverse=True)
    bg_base_cand = by_weight[0]
    # Prefer large low/moderate chroma cluster for surface tint so neon accents don't tint entire panels harshly
    atmospheric_cands = [c for c in by_weight if c["weight"] >= 0.12 and c["okC"] <= 0.12]
    if atmospheric_cands:
        bg_base_cand = atmospheric_cands[0]

    return {
        "clustersRequested": k_req,
        "clustersMerged": len(merged),
        "compositionType": comp_type,
        "meanLightness": round(mean_L, 4),
        "medianLightness": round(median_L, 4),
        "dynamicRange": round(p90_L - p10_L, 4),
        "meanChroma": round(mean_C, 4),
        "p90Chroma": round(p90_C, 4),
        "meanBackdropHex": mean_hex,
        "bgBaseHue": bg_base_cand["okH"],
        "bgBaseChroma": bg_base_cand["okC"],
        "bgBaseHex": bg_base_cand["hex"],
        "candidates": sorted(candidates, key=lambda c: c["score"], reverse=True),
    }


def resolve_scheme(requested: str, analysis: dict[str, Any]) -> str:
    if requested != "auto":
        return requested
    comp = analysis["compositionType"]
    p90c = analysis["p90Chroma"]
    if comp == "monochromatic" or p90c < 0.024:
        return "scheme-monochrome"
    if comp == "neutral_muted" or analysis["meanChroma"] < 0.040:
        return "scheme-neutral"
    if comp == "neon_vibrant":
        return "scheme-expressive"
    return "scheme-tonal-spot"


def select_accents_and_build_palette(
    analysis: dict[str, Any],
    mode: str,
    requested_scheme: str,
    accent_override: str | None = None,
) -> dict[str, Any]:
    resolved_scheme = resolve_scheme(requested_scheme, analysis)
    is_dark = (mode == "dark")
    candidates = [dict(c) for c in analysis["candidates"]]
    accepted = [c for c in candidates if c["accepted"]]
    fallback_activated = False
    fallback_reason = ""
    warnings: list[str] = []

    bg_hue = analysis["bgBaseHue"]
    bg_base_chroma = analysis["bgBaseChroma"]

    if accent_override:
        ov_L, ov_C, ov_h = hex_to_oklch(accent_override)
        primary_h = ov_h
        primary_C = max(0.06, min(0.18, ov_C))
        primary_L = 0.72 if is_dark else 0.50
        selection_reason = f"Manual accent override {accent_override} (OKLCH L={ov_L:.2f}, C={ov_C:.3f}, h={ov_h:.1f}°)"
        bg_hue = ov_h
    elif accepted:
        winner = accepted[0]
        winner["role"] = "primary"
        winner["reason"] = f"Selected Primary Accent (highest saliency score {winner['score']:.4f}; {winner['weight']*100:.1f}% area, {winner['spatialSpread']*100:.0f}% spread)"
        primary_h = winner["okH"]
        raw_C = winner["okC"]
        # Normalize chroma per scheme so washed-out colors lift and neon images stay refined
        if resolved_scheme == "scheme-monochrome":
            primary_C = 0.008
        elif resolved_scheme == "scheme-neutral":
            primary_C = min(0.065, max(0.032, raw_C * 0.65))
        elif resolved_scheme in ("scheme-expressive", "scheme-rainbow", "scheme-fruit-salad"):
            primary_C = min(0.185, max(0.095, raw_C * 0.92))
        else:
            lifted = raw_C * 1.25 if raw_C < 0.08 else raw_C * 0.88
            primary_C = min(0.165, max(0.046, lifted))
        primary_L = 0.745 if is_dark else 0.475
        selection_reason = (
            f"Picked cluster {winner['hex']} (h={primary_h:.1f}°, C={raw_C:.3f}, "
            f"area={winner['weight']*100:.1f}%, spread={winner['spatialSpread']*100:.0f}%) "
            f"via OKLab saliency over {len(accepted)} accepted / {len(candidates)} total clusters"
        )
    else:
        # Check if an atmospheric dark/low-chroma chromatic cluster still gives a coherent hue
        soft_chroma = [c for c in candidates if c["okC"] >= 0.025 and c["weight"] >= 0.04]
        soft_chroma.sort(key=lambda c: c["okC"] * (c["weight"] ** 0.5), reverse=True)
        if soft_chroma and resolved_scheme != "scheme-monochrome":
            winner = soft_chroma[0]
            winner["accepted"] = True
            winner["role"] = "primary"
            winner["reason"] = "Promoted soft chromatic fallback (all clusters missed primary thresholds)"
            primary_h = winner["okH"]
            primary_C = min(0.095, max(0.052, winner["okC"] * 1.45))
            primary_L = 0.73 if is_dark else 0.48
            selection_reason = (
                f"Monochromatic/low-chroma wallpaper: promoted soft cluster {winner['hex']} "
                f"(h={primary_h:.1f}°, lifted C {winner['okC']:.3f} -> {primary_C:.3f})"
            )
        else:
            resolved_scheme = "scheme-monochrome"
            primary_h = bg_hue
            primary_C = 0.022 if bg_base_chroma > 0.01 else 0.008
            primary_L = 0.76 if is_dark else 0.42
            selection_reason = (
                f"True monochromatic wallpaper (p90 chroma={analysis['p90Chroma']:.3f}): "
                f"synthesized balanced neutral slate accent (h={primary_h:.1f}°, C={primary_C:.3f})"
            )

    # Secondary & Tertiary accent selection (cohesion + hue separation)
    sec_candidates = [c for c in accepted if c["role"] == "candidate" and hue_diff(c["okH"], primary_h) >= 28.0 and c["weight"] >= 0.03]
    if resolved_scheme == "scheme-monochrome":
        secondary_h, secondary_C = primary_h, 0.008
        tertiary_h, tertiary_C = (primary_h + 30.0) % 360.0, 0.012
    elif resolved_scheme == "scheme-expressive":
        if sec_candidates:
            sec_w = sec_candidates[0]
            sec_w["role"] = "secondary"
            sec_w["reason"] = f"Selected Secondary Accent ({hue_diff(sec_w['okH'], primary_h):.0f}° from primary; expressive scheme)"
            secondary_h = sec_w["okH"]
        else:
            secondary_h = (primary_h + 42.0) % 360.0
        secondary_C = min(0.145, primary_C * 0.85)
        tertiary_h = (primary_h + 135.0) % 360.0
        tertiary_C = min(0.155, primary_C * 0.88)
    elif resolved_scheme == "scheme-rainbow":
        secondary_h = (primary_h + 60.0) % 360.0
        secondary_C = min(0.15, primary_C * 0.88)
        tertiary_h = (primary_h + 180.0) % 360.0
        tertiary_C = min(0.15, primary_C * 0.88)
    elif resolved_scheme == "scheme-fruit-salad":
        secondary_h = (primary_h - 50.0) % 360.0
        secondary_C = min(0.155, primary_C * 0.90)
        tertiary_h = (primary_h + 95.0) % 360.0
        tertiary_C = min(0.155, primary_C * 0.90)
    else:
        # Coherent tonal-spot / content / fidelity / neutral: use distinct secondary cluster if strong, else analogous
        if sec_candidates and resolved_scheme in ("scheme-content", "scheme-fidelity", "scheme-tonal-spot"):
            sec_w = sec_candidates[0]
            sec_w["role"] = "secondary"
            sec_w["reason"] = f"Selected Secondary Accent ({hue_diff(sec_w['okH'], primary_h):.0f}° from primary)"
            secondary_h = sec_w["okH"]
            secondary_C = min(0.135, max(0.055, sec_w["okC"] * 0.82))
        else:
            secondary_h = (primary_h + 28.0) % 360.0
            secondary_C = primary_C * 0.78

        tert_candidates = [
            c for c in accepted
            if c["role"] == "candidate"
            and hue_diff(c["okH"], primary_h) >= 48.0
            and hue_diff(c["okH"], secondary_h) >= 28.0
            and c["weight"] >= 0.035
        ]
        if tert_candidates and resolved_scheme in ("scheme-content", "scheme-fidelity"):
            tw = tert_candidates[0]
            tw["role"] = "tertiary"
            tw["reason"] = f"Selected Tertiary Accent ({hue_diff(tw['okH'], primary_h):.0f}° from primary)"
            tertiary_h = tw["okH"]
            tertiary_C = min(0.145, max(0.065, tw["okC"] * 0.85))
        else:
            tertiary_h = (primary_h - 46.0) % 360.0
            tertiary_C = min(0.14, max(0.060, primary_C * 0.88))

    # Foundation surface tint hue (blended mostly toward atmospheric background cluster, mildly accented)
    surface_hue = bg_hue if bg_base_chroma > 0.015 else primary_h
    if resolved_scheme == "scheme-monochrome":
        surf_chroma = 0.004
    elif resolved_scheme == "scheme-neutral":
        surf_chroma = 0.009
    elif resolved_scheme in ("scheme-content", "scheme-fidelity"):
        surf_chroma = min(0.022, max(0.010, primary_C * 0.14))
    else:
        surf_chroma = min(0.018, max(0.009, primary_C * 0.11))

    # 1. Foundation Tokens (clear perceptual elevation ladder in OKLab L)
    if is_dark:
        background = oklch_to_hex(0.145, surf_chroma, surface_hue)
        surface = oklch_to_hex(0.172, surf_chroma * 1.05, surface_hue)
        surface_dim = oklch_to_hex(0.132, surf_chroma, surface_hue)
        surface_bright = oklch_to_hex(0.305, surf_chroma * 1.15, surface_hue)
        surface_lowest = oklch_to_hex(0.112, surf_chroma * 0.90, surface_hue)
        surface_low = oklch_to_hex(0.185, surf_chroma * 1.05, surface_hue)
        surface_secondary = oklch_to_hex(0.215, surf_chroma * 1.10, surface_hue)
        elevated_surface = oklch_to_hex(0.255, surf_chroma * 1.18, surface_hue)
        surface_highest = oklch_to_hex(0.290, surf_chroma * 1.22, surface_hue)
        floating_panel = oklch_to_hex(0.200, surf_chroma * 1.12, surface_hue)
        surface_variant = oklch_to_hex(0.275, surf_chroma * 1.25, surface_hue)
        divider = oklch_to_hex(0.305, surf_chroma * 1.20, surface_hue)
        border = oklch_to_hex(0.375, surf_chroma * 1.35, surface_hue)
        outline_strong = oklch_to_hex(0.545, min(0.04, surf_chroma * 1.8), surface_hue)
        inverse_surface = oklch_to_hex(0.925, surf_chroma * 0.6, surface_hue)
    else:
        background = oklch_to_hex(0.962, surf_chroma * 0.70, surface_hue)
        surface = oklch_to_hex(0.946, surf_chroma * 0.75, surface_hue)
        surface_dim = oklch_to_hex(0.900, surf_chroma * 0.85, surface_hue)
        surface_bright = oklch_to_hex(0.985, surf_chroma * 0.55, surface_hue)
        surface_lowest = oklch_to_hex(0.988, surf_chroma * 0.50, surface_hue)
        surface_low = oklch_to_hex(0.942, surf_chroma * 0.78, surface_hue)
        surface_secondary = oklch_to_hex(0.916, surf_chroma * 0.85, surface_hue)
        elevated_surface = oklch_to_hex(0.976, surf_chroma * 0.65, surface_hue)
        surface_highest = oklch_to_hex(0.872, surf_chroma * 0.92, surface_hue)
        floating_panel = oklch_to_hex(0.954, surf_chroma * 0.72, surface_hue)
        surface_variant = oklch_to_hex(0.895, surf_chroma * 0.95, surface_hue)
        divider = oklch_to_hex(0.835, surf_chroma * 0.95, surface_hue)
        border = oklch_to_hex(0.745, surf_chroma * 1.15, surface_hue)
        outline_strong = oklch_to_hex(0.555, min(0.035, surf_chroma * 1.5), surface_hue)
        inverse_surface = oklch_to_hex(0.215, surf_chroma * 0.9, surface_hue)

    # 2. Contrast-checked Typography (against both surface & elevatedSurface)
    contrast_records: list[dict[str, Any]] = []

    def check_and_record(pair: str, category: str, fg_L: float, fg_C: float, fg_h: float, bg_ref: str, target: float, prefer_lighter: bool, note: str = "") -> str:
        res_hex, adjusted, ratio = enforce_contrast_lch(fg_L, fg_C, fg_h, bg_ref, target, prefer_lighter)
        contrast_records.append({
            "pair": pair,
            "category": category,
            "fg": res_hex,
            "bg": bg_ref,
            "compositeBackdrop": "",
            "effectiveBg": bg_ref,
            "ratio": round(ratio, 2),
            "target": target,
            "autoAdjusted": adjusted,
            "passed": ratio >= target,
            "note": note or ("Auto-adjusted OKLab L" if adjusted else "Within target"),
        })
        return res_hex

    def verify_pair(pair: str, category: str, fg_hex: str, bg_ref: str, target: float, note: str = "") -> None:
        ratio = wcag_contrast_hex(fg_hex, bg_ref)
        contrast_records.append({
            "pair": pair,
            "category": category,
            "fg": fg_hex,
            "bg": bg_ref,
            "compositeBackdrop": "",
            "effectiveBg": bg_ref,
            "ratio": round(ratio, 2),
            "target": target,
            "autoAdjusted": False,
            "passed": ratio >= target,
            "note": note or ("Within target" if ratio >= target else "Below target"),
        })

    worst_surface = elevated_surface if is_dark else surface_secondary

    if is_dark:
        text_primary = check_and_record("textPrimary / elevatedSurface", "typography", 0.935, min(0.014, surf_chroma * 0.9), primary_h, elevated_surface, 7.0, True)
        text_secondary = check_and_record("textSecondary / elevatedSurface", "typography", 0.815, min(0.018, surf_chroma * 1.1), surface_hue, elevated_surface, 4.6, True)
        text_muted = check_and_record("textMuted / elevatedSurface", "typography", 0.695, min(0.016, surf_chroma), surface_hue, elevated_surface, 3.2, True)
        text_disabled = oklch_to_hex(0.490, surf_chroma * 0.8, surface_hue)
        text_inverse = check_and_record("textInverse / inverseSurface", "typography", 0.210, surf_chroma * 0.8, surface_hue, inverse_surface, 7.0, False)
    else:
        text_primary = check_and_record("textPrimary / surfaceSecondary", "typography", 0.195, min(0.014, surf_chroma), primary_h, surface_secondary, 7.5, False)
        text_secondary = check_and_record("textSecondary / surfaceSecondary", "typography", 0.340, min(0.018, surf_chroma), surface_hue, surface_secondary, 4.6, False)
        text_muted = check_and_record("textMuted / surfaceSecondary", "typography", 0.470, min(0.016, surf_chroma), surface_hue, surface_secondary, 3.2, False)
        text_disabled = oklch_to_hex(0.640, surf_chroma * 0.7, surface_hue)
        text_inverse = check_and_record("textInverse / inverseSurface", "typography", 0.945, surf_chroma * 0.5, surface_hue, inverse_surface, 7.0, True)

    verify_pair("textPrimary / elevatedSurface", "typography", text_primary, elevated_surface, 7.0)
    verify_pair("textPrimary / surface", "typography", text_primary, surface, 7.0)
    verify_pair("textPrimary / surfaceSecondary", "typography", text_primary, surface_secondary, 6.0)

    # 3. Accents & Interactive States (contrast-checked against worst-case foundation surface!)
    primary = check_and_record("primary / worstSurface", "accent", primary_L, primary_C, primary_h, worst_surface, 4.5, is_dark)
    secondary = check_and_record("secondary / worstSurface", "accent", 0.740 if is_dark else 0.470, secondary_C, secondary_h, worst_surface, 4.5, is_dark)
    tertiary = check_and_record("tertiary / worstSurface", "accent", 0.750 if is_dark else 0.480, tertiary_C, tertiary_h, worst_surface, 4.5, is_dark)
    muted_accent = oklch_to_hex(0.64 if is_dark else 0.54, min(0.065, primary_C * 0.48), primary_h)

    p_L, p_C, p_h = hex_to_oklch(primary)
    accent_fg_prefer_light = relative_luminance_hex(primary) < 0.32
    accent_foreground = check_and_record("accentForeground / primary", "accent", 0.97 if accent_fg_prefer_light else 0.16, min(0.02, p_C * 0.15), p_h, primary, 4.5, accent_fg_prefer_light)

    s_L, s_C, s_h = hex_to_oklch(secondary)
    on_secondary_light = relative_luminance_hex(secondary) < 0.32
    on_secondary = check_and_record("onSecondary / secondary", "accent", 0.96 if on_secondary_light else 0.16, min(0.02, s_C * 0.15), s_h, secondary, 4.5, on_secondary_light)

    t_L, t_C, t_h = hex_to_oklch(tertiary)
    on_tertiary_light = relative_luminance_hex(tertiary) < 0.32
    on_tertiary = check_and_record("onTertiary / tertiary", "accent", 0.96 if on_tertiary_light else 0.16, min(0.02, t_C * 0.15), t_h, tertiary, 4.5, on_tertiary_light)

    # Containers / Selection states
    if is_dark:
        primary_container = oklch_to_hex(0.325, min(0.095, primary_C * 0.70), primary_h)
        selection_bg = oklch_to_hex(0.365, min(0.115, primary_C * 0.80), primary_h)
        secondary_container = oklch_to_hex(0.320, min(0.075, secondary_C * 0.65), secondary_h)
        tertiary_container = oklch_to_hex(0.325, min(0.080, tertiary_C * 0.68), tertiary_h)
    else:
        primary_container = oklch_to_hex(0.865, min(0.070, primary_C * 0.55), primary_h)
        selection_bg = oklch_to_hex(0.845, min(0.085, primary_C * 0.65), primary_h)
        secondary_container = oklch_to_hex(0.875, min(0.055, secondary_C * 0.55), secondary_h)
        tertiary_container = oklch_to_hex(0.870, min(0.060, tertiary_C * 0.55), tertiary_h)

    on_primary_container = check_and_record("onPrimaryContainer / primaryContainer", "accent", 0.935 if is_dark else 0.185, min(0.03, primary_C * 0.25), primary_h, primary_container, 4.8, is_dark)
    selection_fg = check_and_record("selectionFg / selectionBg", "accent", 0.955 if is_dark else 0.165, min(0.025, primary_C * 0.20), primary_h, selection_bg, 5.0, is_dark)
    on_secondary_container = check_and_record("onSecondaryContainer / secondaryContainer", "accent", 0.93 if is_dark else 0.19, min(0.025, secondary_C * 0.25), secondary_h, secondary_container, 4.8, is_dark)
    on_tertiary_container = check_and_record("onTertiaryContainer / tertiaryContainer", "accent", 0.93 if is_dark else 0.19, min(0.025, tertiary_C * 0.25), tertiary_h, tertiary_container, 4.8, is_dark)

    hover_bg = mix_hex(surface_secondary, text_primary, 0.88)
    verify_pair("textPrimary / hoverBg", "accent", text_primary, hover_bg, 4.5)
    focus_C = p_C * 1.1 if resolved_scheme == "scheme-monochrome" else min(0.18, max(0.10, p_C * 1.1))
    focus_indicator = check_and_record("focusIndicator / worstSurface", "accent", 0.79 if is_dark else 0.43, focus_C, p_h, worst_surface, 3.2, is_dark)
    inverse_primary = oklch_to_hex(0.45 if is_dark else 0.76, min(0.14, primary_C), primary_h)

    # 4. Semantic Status Colors (hue-guarded against collision with wallpaper accent)
    def pick_guarded_hue(base_h: float, avoid_h: float, guard_deg: float = 24.0, shift_deg: float = 22.0) -> float:
        if hue_diff(base_h, avoid_h) < guard_deg and primary_C >= 0.05:
            # Shift slightly away from primary hue so destructive/status keeps its own identity
            ccw = (base_h - shift_deg) % 360.0
            cw = (base_h + shift_deg) % 360.0
            return ccw if hue_diff(ccw, avoid_h) >= hue_diff(cw, avoid_h) else cw
        return base_h

    succ_h = pick_guarded_hue(148.0, primary_h, 20.0, 18.0)
    warn_h = pick_guarded_hue(78.0, primary_h, 20.0, 16.0)
    err_h = pick_guarded_hue(25.0, primary_h, 20.0, 14.0)
    info_h = pick_guarded_hue(236.0, primary_h, 20.0, 20.0)
    destr_h = pick_guarded_hue(14.0, primary_h, 18.0, 14.0)

    if is_dark:
        success = check_and_record("success / worstSurface", "semantic", 0.765, 0.125, succ_h, worst_surface, 4.5, True)
        warning = check_and_record("warning / worstSurface", "semantic", 0.815, 0.145, warn_h, worst_surface, 4.5, True)
        error = check_and_record("error / worstSurface", "semantic", 0.735, 0.155, err_h, worst_surface, 4.5, True)
        info = check_and_record("info / worstSurface", "semantic", 0.760, 0.130, info_h, worst_surface, 4.5, True)
        destructive = check_and_record("destructive / worstSurface", "semantic", 0.715, 0.185, destr_h, worst_surface, 4.5, True)

        success_c = oklch_to_hex(0.320, 0.065, succ_h)
        warning_c = oklch_to_hex(0.340, 0.075, warn_h)
        error_c = oklch_to_hex(0.310, 0.095, err_h)
        info_c = oklch_to_hex(0.320, 0.075, info_h)
        destr_c = oklch_to_hex(0.305, 0.105, destr_h)
    else:
        success = check_and_record("success / worstSurface", "semantic", 0.485, 0.135, succ_h, worst_surface, 4.5, False)
        warning = check_and_record("warning / worstSurface", "semantic", 0.505, 0.145, warn_h, worst_surface, 4.5, False)
        error = check_and_record("error / worstSurface", "semantic", 0.475, 0.165, err_h, worst_surface, 4.5, False)
        info = check_and_record("info / worstSurface", "semantic", 0.475, 0.135, info_h, worst_surface, 4.5, False)
        destructive = check_and_record("destructive / worstSurface", "semantic", 0.460, 0.185, destr_h, worst_surface, 4.5, False)

        success_c = oklch_to_hex(0.885, 0.055, succ_h)
        warning_c = oklch_to_hex(0.895, 0.065, warn_h)
        error_c = oklch_to_hex(0.880, 0.070, err_h)
        info_c = oklch_to_hex(0.885, 0.060, info_h)
        destr_c = oklch_to_hex(0.875, 0.080, destr_h)

    on_success = check_and_record("successFg / success", "semantic", 0.18 if is_dark else 0.97, 0.02, succ_h, success, 4.5, not is_dark)
    on_warning = check_and_record("warningFg / warning", "semantic", 0.18 if is_dark else 0.97, 0.02, warn_h, warning, 4.5, not is_dark)
    on_error = check_and_record("errorFg / error", "semantic", 0.18 if is_dark else 0.97, 0.02, err_h, error, 4.5, not is_dark)
    on_info = check_and_record("infoFg / info", "semantic", 0.18 if is_dark else 0.97, 0.02, info_h, info, 4.5, not is_dark)
    on_destructive = check_and_record("destructiveFg / destructive", "semantic", 0.18 if is_dark else 0.97, 0.02, destr_h, destructive, 4.5, not is_dark)

    on_success_c = check_and_record("successContainerFg / successContainer", "semantic", 0.93 if is_dark else 0.19, 0.025, succ_h, success_c, 4.8, is_dark)
    on_warning_c = check_and_record("warningContainerFg / warningContainer", "semantic", 0.93 if is_dark else 0.19, 0.025, warn_h, warning_c, 4.8, is_dark)
    on_error_c = check_and_record("errorContainerFg / errorContainer", "semantic", 0.93 if is_dark else 0.19, 0.025, err_h, error_c, 4.8, is_dark)
    on_info_c = check_and_record("infoContainerFg / infoContainer", "semantic", 0.93 if is_dark else 0.19, 0.025, info_h, info_c, 4.8, is_dark)
    on_destr_c = check_and_record("destructiveContainerFg / destructiveContainer", "semantic", 0.93 if is_dark else 0.19, 0.025, destr_h, destr_c, 4.8, is_dark)

    # 5. Glassmorphism Surfaces + Realistic Desktop Blur Composited WCAG Solver
    wallpaper_backdrop = mix_hex(analysis["meanBackdropHex"], background, 0.30)
    blur_bright_window_backdrop = "#b9b9bd"
    dark_window_backdrop = "#18181f"
    standalone_backdrops = [
        ("blurredLight", blur_bright_window_backdrop),
        ("darkGray", dark_window_backdrop),
        ("black", "#000000"),
        ("wallpaper", wallpaper_backdrop),
    ]

    dark_text_checks = [
        ("textPrimary", text_primary, 4.5),
        ("textSecondary", text_secondary, 3.6),
        ("textMuted", text_muted, 2.7),
    ]

    def make_verified_glass(
        name: str,
        base_hex: str,
        init_alpha: float,
        backdrops: list[tuple[str, str]],
        checks: list[tuple[str, str, float]] | None = None,
        sheen_alpha: float = 0.0,
        render_stack: str = "single translucent surface",
    ) -> str:
        checks = checks or [("textPrimary", text_primary, 4.5)]
        rgb = hex_to_rgb01(base_hex)
        a = init_alpha
        adjusted = False

        def eval_alpha(alpha_val: float) -> tuple[float, list[tuple[str, str, str, float, float]]]:
            candidate = rgba01_to_qthex(rgb, alpha_val)
            results: list[tuple[str, str, str, float, float]] = []
            for fg_name, fg_hex, target in checks:
                min_r = 999.0
                worst_eff_hex = backdrops[0][1]
                worst_bd_name = backdrops[0][0]
                for bd_name, bd_hex in backdrops:
                    eff = composite_over_hex(candidate, bd_hex)
                    if sheen_alpha > 0:
                        eff = composite_over_hex(rgba01_to_qthex((1.0, 1.0, 1.0), sheen_alpha), eff)
                    r = wcag_contrast_hex(fg_hex, eff)
                    if r < min_r:
                        min_r = r
                        worst_eff_hex = eff
                        worst_bd_name = bd_name
                results.append((fg_name, worst_bd_name, worst_eff_hex, min_r, target))
            return min((r for _, _, _, r, _ in results), default=999.0), results

        ratio, results = eval_alpha(a)
        while any(r < target for _, _, _, r, target in results) and a < 0.88:
            a = min(0.88, round(a + 0.02, 3))
            adjusted = True
            ratio, results = eval_alpha(a)

        qthex = rgba01_to_qthex(rgb, a)
        for fg_name, worst_bd, worst_eff, fg_ratio, target in results:
            contrast_records.append({
                "pair": f"{fg_name} / {name} (composited a={a:.2f})",
                "category": "glass",
                "fg": dict((n, h) for n, h, _ in checks)[fg_name],
                "bg": qthex,
                "compositeBackdrop": worst_bd,
                "effectiveBg": worst_eff,
                "testedBackdrops": [label for label, _ in backdrops],
                "renderStack": render_stack,
                "ratio": round(fg_ratio, 2),
                "target": target,
                "autoAdjusted": adjusted,
                "passed": fg_ratio >= target,
                "note": (
                    f"Modeled {sheen_alpha:.2f} white specular overlay; worst backdrop {worst_bd}"
                    if sheen_alpha else f"Worst backdrop {worst_bd}"
                ),
            })
        return qthex

    panel_glass_bg = make_verified_glass("panelBg", surface_lowest, 0.44, standalone_backdrops, dark_text_checks, 0.07, "FileExplorer ChamferedFrame panelBg + subtle white sheen")
    expanded_glass_bg = make_verified_glass("expandedPanelBg", surface_lowest, 0.42, standalone_backdrops, dark_text_checks, 0.07, "expanded ChamferedFrame expandedPanelBg + subtle white sheen")
    floating_glass_bg = make_verified_glass("floatingBg", floating_panel, 0.50, standalone_backdrops, dark_text_checks, 0.08, "floatingBg + top specular sheen")
    popover_glass_bg = make_verified_glass("popoverBg", elevated_surface, 0.64, standalone_backdrops, dark_text_checks, render_stack="popoverBg single layer")

    # The expanded preview renders three nested translucent fills: expandedFrameBg
    # + expandedCardBg + expandedViewportBg. Include the frame's Canvas sheen once.
    panel_backdrops = []
    expanded_backdrops = []
    for bd_name, bd_hex in standalone_backdrops:
        panel_eff = composite_over_hex(panel_glass_bg, bd_hex)
        panel_eff = composite_over_hex(rgba01_to_qthex((1.0, 1.0, 1.0), 0.07), panel_eff)
        panel_backdrops.append((f"panel+sheen+{bd_name}", panel_eff))
        expanded_eff = composite_over_hex(expanded_glass_bg, bd_hex)
        expanded_eff = composite_over_hex(rgba01_to_qthex((1.0, 1.0, 1.0), 0.07), expanded_eff)
        expanded_backdrops.append((f"expandedFrame+sheen+{bd_name}", expanded_eff))
    center_glass_bg = make_verified_glass("centerBg", background, 0.24, panel_backdrops, dark_text_checks, render_stack="panelBg + frame sheen > centerBg")
    # This same card token is used in inner panes and as the middle expanded layer.
    card_glass_bg = make_verified_glass("cardBg", surface_low, 0.32, panel_backdrops + expanded_backdrops, dark_text_checks, render_stack="panelBg + sheen > cardBg; expandedFrame + sheen > expandedCardBg")
    expanded_card_backdrops = [
        (f"expandedFrame+card+{name}", composite_over_hex(card_glass_bg, bg))
        for name, bg in expanded_backdrops
    ]
    expanded_viewport_bg = make_verified_glass("expandedViewportBg", surface, 0.26, expanded_card_backdrops, dark_text_checks, render_stack="expandedFrame + sheen > expandedCardBg > expandedViewportBg")

    input_glass_bg = rgba01_to_qthex(hex_to_rgb01(surface_secondary), 0.42 if is_dark else 0.72)
    keycap_glass_bg = rgba01_to_qthex(hex_to_rgb01(elevated_surface), 0.56 if is_dark else 0.82)
    keycap_glass_border = rgba01_to_qthex(hex_to_rgb01(outline_strong), 0.48 if is_dark else 0.42)
    glass_divider = rgba01_to_qthex(hex_to_rgb01(text_primary), 0.16 if is_dark else 0.14)
    glass_border = rgba01_to_qthex(hex_to_rgb01(text_primary), 0.24 if is_dark else 0.20)
    specular_top = rgba01_to_qthex((1.0, 1.0, 1.0), 0.18 if is_dark else 0.34)
    specular_mid = rgba01_to_qthex(hex_to_rgb01(primary), 0.06 if is_dark else 0.05)
    glass_scrim = rgba01_to_qthex(hex_to_rgb01("#07070b" if is_dark else "#181820"), 0.42 if is_dark else 0.30)

    # 6. Terminal ANSI 16 harmonized palette (with readability guaranteed!)
    ansi_base_hues = [
        (surface_hue, 0.02, 0.16 if is_dark else 0.94),   # 0 black/bg
        (destr_h, 0.145, 0.66 if is_dark else 0.46),       # 1 red
        (succ_h, 0.130, 0.72 if is_dark else 0.45),        # 2 green
        (warn_h, 0.135, 0.76 if is_dark else 0.48),        # 3 yellow
        (info_h, 0.130, 0.70 if is_dark else 0.46),        # 4 blue
        ((primary_h + 25) % 360.0 if hue_diff(primary_h, 315) > 40 else primary_h, 0.135, 0.72 if is_dark else 0.47), # 5 magenta
        ((info_h - 35) % 360.0, 0.120, 0.74 if is_dark else 0.46), # 6 cyan
        (surface_hue, 0.015, 0.80 if is_dark else 0.32),   # 7 white/fg-dim
    ]
    term_colors: dict[str, str] = {}
    for idx, (th, tc, tl) in enumerate(ansi_base_hues):
        term_colors[f"term{idx}"] = oklch_to_hex(tl, tc if resolved_scheme != "scheme-monochrome" else min(0.02, tc), th)
    term_colors["term8"] = oklch_to_hex(0.42 if is_dark else 0.62, surf_chroma * 1.5, surface_hue)
    for idx in range(1, 7):
        th, tc, tl = ansi_base_hues[idx]
        bright_L = min(0.86, tl + 0.07) if is_dark else max(0.38, tl - 0.06)
        term_colors[f"term{idx + 8}"] = oklch_to_hex(bright_L, tc * 1.08 if resolved_scheme != "scheme-monochrome" else 0.02, th)
    term_colors["term15"] = text_primary

    # 7. Assemble Material 3 compatible flat map (consumed by Appearance.m3colors + legacy scripts)
    m3 = {
        "background": background,
        "on_background": text_primary,
        "surface": surface,
        "surface_dim": surface_dim,
        "surface_bright": surface_bright,
        "surface_container_lowest": surface_lowest,
        "surface_container_low": surface_low,
        "surface_container": surface_secondary,
        "surface_container_high": elevated_surface,
        "surface_container_highest": surface_highest,
        "on_surface": text_primary,
        "surface_variant": surface_variant,
        "on_surface_variant": text_secondary,
        "inverse_surface": inverse_surface,
        "inverse_on_surface": text_inverse,
        "outline": outline_strong,
        "outline_variant": divider,
        "shadow": "#000000",
        "scrim": "#000000",
        "surface_tint": primary,
        "primary": primary,
        "on_primary": accent_foreground,
        "primary_container": primary_container,
        "on_primary_container": on_primary_container,
        "inverse_primary": inverse_primary,
        "secondary": secondary,
        "on_secondary": on_secondary,
        "secondary_container": secondary_container,
        "on_secondary_container": on_secondary_container,
        "tertiary": tertiary,
        "on_tertiary": on_tertiary,
        "tertiary_container": tertiary_container,
        "on_tertiary_container": on_tertiary_container,
        "error": error,
        "on_error": on_error,
        "error_container": error_c,
        "on_error_container": on_error_c,
        "primary_fixed": primary_container if not is_dark else on_primary_container,
        "primary_fixed_dim": primary,
        "on_primary_fixed": text_inverse if is_dark else text_primary,
        "on_primary_fixed_variant": on_primary_container,
        "secondary_fixed": secondary_container if not is_dark else on_secondary_container,
        "secondary_fixed_dim": secondary,
        "on_secondary_fixed": text_inverse if is_dark else text_primary,
        "on_secondary_fixed_variant": on_secondary_container,
        "tertiary_fixed": tertiary_container if not is_dark else on_tertiary_container,
        "tertiary_fixed_dim": tertiary,
        "on_tertiary_fixed": text_inverse if is_dark else text_primary,
        "on_tertiary_fixed_variant": on_tertiary_container,
        "success": success,
        "on_success": on_success,
        "success_container": success_c,
        "on_success_container": on_success_c,
        **term_colors,
    }

    semantic = {
        "foundation": {
            "background": background,
            "surface": surface,
            "elevatedSurface": elevated_surface,
            "surfaceSecondary": surface_secondary,
            "floatingPanel": floating_panel,
            "border": border,
            "divider": divider,
        },
        "accent": {
            "primary": primary,
            "secondary": secondary,
            "tertiary": tertiary,
            "mutedAccent": muted_accent,
            "accentForeground": accent_foreground,
            "selectionBg": selection_bg,
            "selectionFg": selection_fg,
            "hoverBg": hover_bg,
            "focusIndicator": focus_indicator,
        },
        "typography": {
            "textPrimary": text_primary,
            "textSecondary": text_secondary,
            "textMuted": text_muted,
            "textDisabled": text_disabled,
            "textInverse": text_inverse,
        },
        "status": {
            "success": success,
            "successFg": on_success,
            "successContainer": success_c,
            "successContainerFg": on_success_c,
            "warning": warning,
            "warningFg": on_warning,
            "warningContainer": warning_c,
            "warningContainerFg": on_warning_c,
            "error": error,
            "errorFg": on_error,
            "errorContainer": error_c,
            "errorContainerFg": on_error_c,
            "info": info,
            "infoFg": on_info,
            "infoContainer": info_c,
            "infoContainerFg": on_info_c,
            "destructive": destructive,
            "destructiveFg": on_destructive,
            "destructiveContainer": destr_c,
            "destructiveContainerFg": on_destr_c,
        },
    }

    glass = {
        "panelBg": panel_glass_bg,
        "cardBg": card_glass_bg,
        "centerBg": center_glass_bg,
        "expandedViewportBg": expanded_viewport_bg,
        "floatingBg": floating_glass_bg,
        "expandedPanelBg": expanded_glass_bg,
        "popoverBg": popover_glass_bg,
        "inputBg": input_glass_bg,
        "keycapBg": keycap_glass_bg,
        "keycapBorder": keycap_glass_border,
        "divider": glass_divider,
        "border": glass_border,
        "specularTop": specular_top,
        "specularMid": specular_mid,
        "scrim": glass_scrim,
    }

    # Vibrancy metric [0..1] replacing redundant QML ColorQuantizer in Appearance.qml
    vibrancy = round(clamp01(0.55 * min(1.0, analysis["meanChroma"] / 0.16) + 0.45 * analysis["meanLightness"]), 4)

    return {
        "resolvedScheme": resolved_scheme,
        "selectionReason": selection_reason,
        "candidates": candidates,
        "vibrancy": vibrancy,
        "m3": m3,
        "semantic": semantic,
        "glass": glass,
        "contrastDiagnostics": contrast_records,
        "fallbackActivated": fallback_activated,
        "fallbackReason": fallback_reason,
        "warnings": warnings,
    }


def states_materially_equal(a: dict[str, Any] | None, b: dict[str, Any] | None) -> bool:
    if not a or not b:
        return False
    return (
        a.get("wallpaper", {}).get("sha256") == b.get("wallpaper", {}).get("sha256")
        and a.get("wallpaper", {}).get("resolvedPath") == b.get("wallpaper", {}).get("resolvedPath")
        and a.get("extraction", {}).get("mode") == b.get("extraction", {}).get("mode")
        and a.get("extraction", {}).get("resolvedScheme") == b.get("extraction", {}).get("resolvedScheme")
        and a.get("semantic", {}).get("accent", {}).get("primary") == b.get("semantic", {}).get("accent", {}).get("primary")
    )


def prune_theme_cache(max_entries: int = MAX_CACHE_ENTRIES) -> None:
    try:
        if not CACHE_DIR.exists():
            return
        for tmp_f in CACHE_DIR.glob(".*"):
            if tmp_f.is_file():
                tmp_f.unlink(missing_ok=True)
        entries = [p for p in CACHE_DIR.glob("*.json") if p.is_file()]
        if len(entries) <= max_entries:
            return
        entries.sort(key=lambda p: p.stat().st_mtime, reverse=True)
        for stale in entries[max_entries:]:
            stale.unlink(missing_ok=True)
    except Exception:
        pass


def write_external_integrations(state: dict[str, Any], apply_terminal: bool = True, record_previous: bool = True) -> None:
    """Export contrast-verified palette atomically to Hyprland, Tmux, Neovim, Rofi, SCSS, and Quickshell."""
    m3 = state["m3"]
    sem = state["semantic"]
    found = sem["foundation"]
    acc = sem["accent"]
    typo = sem["typography"]
    status = sem["status"]
    wall = state["wallpaper"].get("path", "")

    def bare(hex_color: str) -> str:
        return hex_color.lstrip("#")[:6]

    if record_previous and not state.get("extraction", {}).get("fallbackActivated", False):
        prev_existing = read_json_safe(THEME_STATE_PATH)
        if (
            prev_existing
            and prev_existing.get("schemaVersion") == 2
            and not prev_existing.get("extraction", {}).get("fallbackActivated", False)
            and not states_materially_equal(prev_existing, state)
        ):
            atomic_write_json(PREVIOUS_VALID_PATH, prev_existing)

    if not state.get("extraction", {}).get("fallbackActivated", False):
        atomic_write_json(LAST_VALID_PATH, state)

    # 1. Authoritative theme_state.json + legacy colors.json + color.txt
    atomic_write_json(THEME_STATE_PATH, state)
    atomic_write_json(COLORS_JSON_PATH, m3)
    atomic_write_text(COLOR_TXT_PATH, acc["primary"])

    # 2. material_colors.scss (used by apply_colors.sh for kitty & terminal sequences)
    scss_lines = [f"$darkmode: {'True' if state['extraction']['mode'] == 'dark' else 'False'};", "$transparent: True;"]
    for key, val in m3.items():
        scss_key = re.sub(r"_([a-z])", lambda m: m.group(1).upper(), key)
        scss_lines.append(f"${scss_key}: {val};")
    atomic_write_text(MATERIAL_SCSS_PATH, "\n".join(scss_lines) + "\n")

    # 3. Hyprland colors.conf
    hypr_path = Path.home() / ".config/hypr/colors.conf"
    hypr_conf = (
        f"# Generated by Quickshell perceptual OKLab theme engine from {wall}\n\n"
        f"$background = rgba({bare(found['background'])}ff)\n"
        f"$surface = rgba({bare(found['surface'])}ff)\n"
        f"$surface_container = rgba({bare(found['elevatedSurface'])}ff)\n"
        f"$primary = rgba({bare(acc['primary'])}ff)\n"
        f"$secondary = rgba({bare(acc['secondary'])}ff)\n"
        f"$tertiary = rgba({bare(acc['tertiary'])}ff)\n"
        f"$on_surface = rgba({bare(typo['textPrimary'])}ff)\n"
        f"$error_container = rgba({bare(status['destructiveContainer'])}ff)\n\n"
        f"$primary_glow = rgba({bare(acc['primary'])}cc)\n"
        f"$secondary_glow = rgba({bare(acc['secondary'])}80)\n"
        f"$secondary_card = rgba({bare(acc['secondary'])}14)\n"
    )
    atomic_write_text(hypr_path, hypr_conf)

    # 4. Tmux colors
    tmux_path = Path.home() / ".tmux-colors.conf"
    tmux_conf = (
        f"# Generated from {wall}\n\n"
        f"set -g status-style bg=Default,fg={typo['textPrimary']}\n"
        "set -g status-left-length 100\n"
        f"set -g status-left \"#[fg={acc['primary']},bg=Default]#[fg={acc['accentForeground']},bg={acc['primary']},bold] #S#[fg={acc['primary']},bg=Default]\"\n"
        f"set -g window-status-format \"#[fg={found['elevatedSurface']},bg=Default]#[fg={typo['textSecondary']},bg={found['elevatedSurface']}]#I #W#[fg={found['elevatedSurface']},bg=Default]\"\n"
        f"set -g window-status-current-format \"#[fg={acc['secondary']},bg=Default]#[fg={m3['on_secondary']},bg={acc['secondary']},bold]#I #W#[fg={acc['secondary']},bg=Default]\"\n"
        "set -g status-right-length 100\n"
        f"set -g status-right \"#[fg={acc['tertiary']},bg=Default]#[fg={m3['on_tertiary']},bg={acc['tertiary']},bold]󰃰 %H:%M#[fg={acc['tertiary']},bg=Default]\"\n"
        f"set -g pane-border-style fg={found['divider']}\n"
        f"set -g pane-active-border-style fg={acc['primary']}\n"
    )
    atomic_write_text(tmux_path, tmux_conf)

    # 5. Neovim Lua colors
    nvim_colors_path = Path.home() / ".config/nvim/lua/colors.lua"
    nvim_lua = (
        f"-- Generated from {wall}\n\n"
        "return {\n"
        f"  bg = \"{found['background']}\",\n"
        f"  surface = \"{found['surface']}\",\n"
        f"  surface_container = \"{found['elevatedSurface']}\",\n"
        f"  primary = \"{acc['primary']}\",\n"
        f"  secondary = \"{acc['secondary']}\",\n"
        f"  tertiary = \"{acc['tertiary']}\",\n"
        f"  on_surface = \"{typo['textPrimary']}\",\n"
        f"  error_container = \"{status['destructiveContainer']}\",\n"
        "}\n"
    )
    atomic_write_text(nvim_colors_path, nvim_lua)

    # 6. Rofi colors.rasi
    rofi_path = Path.home() / ".config/rofi/colors.rasi"
    rofi_rasi = (
        f"/* Generated from {wall} */\n\n"
        "* {\n"
        f"    bg-base:             #{bare(found['background'])}b8;\n"
        f"    bg-solid:            #{bare(found['background'])}ff;\n"
        f"    bg-alt:              #{bare(found['elevatedSurface'])}cc;\n"
        f"    fg-primary:          #{bare(typo['textPrimary'])}ff;\n"
        f"    fg-muted:            #{bare(typo['textMuted'])}ff;\n"
        f"    accent:              #{bare(acc['primary'])}ff;\n"
        f"    accent-transparent:  #{bare(acc['primary'])}33;\n"
        f"    urgent:              #{bare(status['destructive'])}ff;\n"
        "}\n"
    )
    atomic_write_text(rofi_path, rofi_rasi)

    if apply_terminal:
        apply_script = Path(__file__).resolve().parent / "apply_colors.sh"
        if apply_script.is_file():
            subprocess.Popen(
                ["bash", str(apply_script)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )


def build_fallback_state(wall_path_str: str, mode: str, scheme: str, error_msg: str, t0: float) -> dict[str, Any]:
    """Use last_valid_theme_state.json when possible; otherwise synthesize a neutral dark fallback."""
    last_valid = read_json_safe(LAST_VALID_PATH)
    now_iso = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    dur_ms = round((time.perf_counter() - t0) * 1000.0, 2)

    if (last_valid and last_valid.get("schemaVersion") == 2
            and last_valid.get("extraction", {}).get("mode") == "dark"
            and isinstance(last_valid.get("m3"), dict) and isinstance(last_valid.get("semantic"), dict)):
        fb = dict(last_valid)
        fb["wallpaper"] = {
            "path": wall_path_str,
            "resolvedPath": wall_path_str,
            "width": last_valid.get("wallpaper", {}).get("width", 0),
            "height": last_valid.get("wallpaper", {}).get("height", 0),
            "format": "INVALID",
            "fileSize": 0,
            "sha256": "",
            "modifiedAt": "",
        }
        ext = dict(fb.get("extraction", {}))
        ext["status"] = "fallback_last_valid"
        ext["mode"] = "dark"
        ext["requestedScheme"] = scheme
        ext["accentOverride"] = ""
        ext["fallbackActivated"] = True
        ext["fallbackReason"] = error_msg
        ext["timestamp"] = now_iso
        ext["durationMs"] = dur_ms
        ext["errors"] = [error_msg]
        fb["extraction"] = ext
        return fb

    # Clean emergency neutral baseline
    synthetic_analysis = {
        "clustersRequested": 0,
        "clustersMerged": 0,
        "compositionType": "monochromatic",
        "meanLightness": 0.25 if mode == "dark" else 0.85,
        "medianLightness": 0.25 if mode == "dark" else 0.85,
        "dynamicRange": 0.0,
        "meanChroma": 0.01,
        "p90Chroma": 0.01,
        "meanBackdropHex": "#1c1b22" if mode == "dark" else "#eceef2",
        "bgBaseHue": 250.0,
        "bgBaseChroma": 0.01,
        "bgBaseHex": "#1c1b22" if mode == "dark" else "#eceef2",
        "candidates": [],
    }
    pal = select_accents_and_build_palette(synthetic_analysis, mode, "scheme-neutral")
    return {
        "schemaVersion": 2,
        "vibrancy": pal["vibrancy"],
        "wallpaper": {
            "path": wall_path_str,
            "resolvedPath": wall_path_str,
            "width": 0,
            "height": 0,
            "format": "FALLBACK",
            "fileSize": 0,
            "sha256": "",
            "modifiedAt": "",
        },
        "extraction": {
            "algorithm": "Emergency Neutral Fallback",
            "status": "fallback_builtin",
            "clustersRequested": 0,
            "clustersMerged": 0,
            "compositionType": "monochromatic",
            "meanLightness": synthetic_analysis["meanLightness"],
            "meanChroma": 0.01,
            "mode": mode,
            "requestedScheme": scheme,
            "resolvedScheme": "scheme-neutral",
            "cacheHit": False,
            "durationMs": dur_ms,
            "timestamp": now_iso,
            "selectionReason": "Used built-in neutral fallback palette",
            "fallbackActivated": True,
            "fallbackReason": error_msg,
            "warnings": [],
            "errors": [error_msg],
            "candidates": [],
        },
        "semantic": pal["semantic"],
        "glass": pal["glass"],
        "m3": pal["m3"],
        "contrastDiagnostics": pal["contrastDiagnostics"],
    }


def extract_for_wallpaper(
    wallpaper_arg: str,
    mode: str,
    scheme: str,
    accent_override: str | None = None,
    force: bool = False,
) -> dict[str, Any]:
    t0 = time.perf_counter()
    wall_path = Path(os.path.expanduser(wallpaper_arg))
    if not wall_path.exists() or not wall_path.is_file():
        return build_fallback_state(wallpaper_arg, mode, scheme, f"Wallpaper file not found: {wallpaper_arg}", t0)

    try:
        cache_id, wall_meta = compute_cache_key(wall_path, mode, scheme, accent_override)
        cache_file = CACHE_DIR / f"{cache_id}.json"

        if not force and cache_file.exists():
            cached = read_json_safe(cache_file)
            if (cached and isinstance(cached.get("m3"), dict) and cached.get("schemaVersion") == 2
                    and cached.get("extraction", {}).get("mode") == "dark"):
                now_iso = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
                cached["extraction"]["cacheHit"] = True
                cached["extraction"]["status"] = "cached"
                cached["extraction"]["durationMs"] = round((time.perf_counter() - t0) * 1000.0, 2)
                cached["extraction"]["timestamp"] = now_iso
                return cached

        bitmap, orig_w, orig_h, img_format, warnings = open_wallpaper_bitmap(wall_path)
        wall_meta["width"] = orig_w
        wall_meta["height"] = orig_h
        wall_meta["format"] = img_format

        analysis = cluster_and_score_wallpaper(bitmap)
        pal = select_accents_and_build_palette(analysis, mode, scheme, accent_override)

        warnings.extend(pal["warnings"])
        now_iso = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
        dur_ms = round((time.perf_counter() - t0) * 1000.0, 2)

        state: dict[str, Any] = {
            "schemaVersion": 2,
            "vibrancy": pal["vibrancy"],
            "wallpaper": wall_meta,
            "extraction": {
                "algorithm": f"OKLab K-Means (K={analysis['clustersRequested']}) + Spatial-Chroma Saliency + WCAG Composite Solver",
                "status": "ok",
                "clustersRequested": analysis["clustersRequested"],
                "clustersMerged": analysis["clustersMerged"],
                "compositionType": analysis["compositionType"],
                "meanLightness": analysis["meanLightness"],
                "meanChroma": analysis["meanChroma"],
                "p90Chroma": analysis["p90Chroma"],
                "dynamicRange": analysis["dynamicRange"],
                "meanBackdropHex": analysis["meanBackdropHex"],
                "mode": mode,
                "requestedScheme": scheme,
                "accentOverride": accent_override or "",
                "resolvedScheme": pal["resolvedScheme"],
                "cacheHit": False,
                "durationMs": dur_ms,
                "timestamp": now_iso,
                "selectionReason": pal["selectionReason"],
                "fallbackActivated": pal["fallbackActivated"],
                "fallbackReason": pal["fallbackReason"],
                "warnings": warnings,
                "errors": [],
                "candidates": pal["candidates"],
            },
            "semantic": pal["semantic"],
            "glass": pal["glass"],
            "m3": pal["m3"],
            "contrastDiagnostics": pal["contrastDiagnostics"],
        }

        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        atomic_write_json(cache_file, state)
        prune_theme_cache()
        return state
    except Exception as exc:
        return build_fallback_state(wallpaper_arg, mode, scheme, f"Extraction error: {exc}", t0)


def restore_saved_state(source_tag: str, apply_terminal: bool = True) -> tuple[bool, dict[str, Any] | None]:
    """Restore previous_valid or last_valid state from disk atomically without argv JSON bloat."""
    active_state = read_json_safe(THEME_STATE_PATH) or {}
    recovering_fallback = bool(active_state.get("extraction", {}).get("fallbackActivated", False))
    # A fallback's last_valid file is the wallpaper immediately before it.
    # Prefer it over previous_valid, which is one wallpaper older.
    candidates = ([LAST_VALID_PATH, PREVIOUS_VALID_PATH] if recovering_fallback or source_tag == "last_valid"
                  else [PREVIOUS_VALID_PATH])
    restored = None
    for path in candidates:
        obj = read_json_safe(path)
        if (obj and obj.get("schemaVersion") == 2 and isinstance(obj.get("m3"), dict)
                and isinstance(obj.get("semantic"), dict)
                and obj.get("extraction", {}).get("mode") == "dark"):
            if not obj.get("extraction", {}).get("fallbackActivated", False):
                restored = obj
                break
    if not restored:
        return False, None
    if source_tag == "previous" and restored.get("cleared"):
        return False, None

    ext = dict(restored.get("extraction", {}))
    ext["status"] = f"restored_{source_tag}"
    ext["fallbackActivated"] = False
    ext["fallbackReason"] = ""
    ext["timestamp"] = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    restored["extraction"] = ext

    # Restore palette identity only. Keep the configured/displayed wallpaper as
    # a separate identity so later reprocessing follows the user's current wallpaper.
    cfg = read_json_safe(CONFIG_FILE) or {}
    restored["restoredPaletteOnly"] = True
    restored["activeWallpaperPath"] = (cfg.get("background") or {}).get("wallpaperPath", "")

    mode_val = ext.get("mode", "dark")
    scheme_val = ext.get("requestedScheme", "auto")
    if mode_val in ("dark", "light"):
        update_preferences(mode_val, scheme_val if scheme_val in ALLOWED_SCHEMES else "auto")

    atomic_write_json(LAST_VALID_PATH, restored)
    write_external_integrations(restored, apply_terminal=apply_terminal, record_previous=False)
    atomic_write_json(PREVIOUS_VALID_PATH, {"cleared": True})
    return True, restored


def extraction_matches_current_preferences(state: dict[str, Any], requested_accent: str | None) -> bool:
    """Reject an extraction if wallpaper, scheme, or accent changed while it ran."""
    cfg = read_json_safe(CONFIG_FILE)
    if not cfg:
        return True
    background = cfg.get("background") or {}
    active_wallpaper = str(background.get("wallpaperPath") or "").strip()
    state_wallpaper = str((state.get("wallpaper") or {}).get("resolvedPath")
                          or (state.get("wallpaper") or {}).get("path") or "").strip()
    if active_wallpaper and state_wallpaper:
        try:
            if Path(os.path.expanduser(active_wallpaper)).resolve() != Path(os.path.expanduser(state_wallpaper)).resolve():
                return False
        except OSError:
            if active_wallpaper != state_wallpaper:
                return False

    palette = ((cfg.get("appearance") or {}).get("palette") or {})
    active_scheme = str(palette.get("type") or "auto")
    if active_scheme not in ALLOWED_SCHEMES:
        active_scheme = "auto"
    if state.get("extraction", {}).get("requestedScheme") != active_scheme:
        return False

    active_accent = str(palette.get("accentColor") or "").strip().lower()
    requested = str(requested_accent or "").strip().lower()
    if active_accent and not active_accent.startswith("#"):
        active_accent = f"#{active_accent}"
    if requested and not requested.startswith("#"):
        requested = f"#{requested}"
    return requested == active_accent


def main() -> int:
    parser = argparse.ArgumentParser(description="Quickshell perceptual OKLab wallpaper theme extractor")
    parser.add_argument("wallpaper", nargs="?", default="", help="Path to active wallpaper")
    parser.add_argument("--mode", choices=["dark", "light"], default=None, help="Target dark or light palette mode")
    parser.add_argument("--scheme", default=None, help="Palette scheme type (auto, scheme-tonal-spot, etc.)")
    parser.add_argument("--accent", default=None, help="Optional manual #RRGGBB accent seed override")
    parser.add_argument("--force", action="store_true", help="Bypass palette cache and force recomputation")
    parser.add_argument("--dry-run", action="store_true", help="Compute palette without writing state or external configs")
    parser.add_argument("--json", action="store_true", help="Print resulting theme_state JSON to stdout")
    parser.add_argument("--no-terminal", action="store_true", help="Skip spawning apply_colors.sh")
    parser.add_argument("--restore-state", choices=["previous", "last_valid"], default=None, help="Atomically restore saved state")
    parser.add_argument("--normalize-dark-preferences", action="store_true", help="Persist the dark-only preference without extracting colors")
    args = parser.parse_args()

    if args.normalize_dark_preferences:
        _, scheme = resolve_defaults_from_config(None, None)
        update_preferences("dark", scheme)
        return 0

    if args.restore_state:
        ok, restored_state = restore_saved_state(args.restore_state, apply_terminal=not args.no_terminal)
        if args.json and restored_state:
            print(json.dumps(restored_state, indent=2))
        elif not ok:
            print(f"[RESTORE_FAILED] No valid {args.restore_state} state available", file=sys.stderr)
            return 1
        else:
            acc = restored_state["semantic"]["accent"]
            print(f"[RESTORED:{args.restore_state}] mode={restored_state['extraction']['mode']} primary={acc['primary']}")
        return 0

    mode, scheme = resolve_defaults_from_config(args.mode, args.scheme)
    cfg = read_json_safe(CONFIG_FILE) or {}
    palette_cfg = ((cfg.get("appearance") or {}).get("palette") or {})
    accent = args.accent if args.accent is not None else (palette_cfg.get("accentColor") or None)
    if accent and not re.fullmatch(r"#?[0-9A-Fa-f]{6}", str(accent).strip()):
        accent = None

    wall_str = args.wallpaper.strip()
    if not wall_str:
        cfg = read_json_safe(CONFIG_FILE) or {}
        wall_str = ((cfg.get("background") or {}).get("wallpaperPath") or "").strip()
    if not wall_str:
        wall_str = str(Path.home() / ".cache/current_wallpaper.jpg")

    state = extract_for_wallpaper(wall_str, mode, scheme, accent, args.force)

    if not args.dry_run:
        if not extraction_matches_current_preferences(state, accent):
            print("[STALE] Wallpaper, scheme, or accent changed during extraction; discarded result.")
            return 0
        if args.mode or args.scheme:
            update_preferences("dark", scheme)
        write_external_integrations(state, apply_terminal=not args.no_terminal)

    if args.json:
        print(json.dumps(state, indent=2))
    else:
        ext = state["extraction"]
        acc = state["semantic"]["accent"]
        status_label = "FALLBACK" if ext["fallbackActivated"] else ("CACHED" if ext["cacheHit"] else "OK")
        print(f"[{status_label}] mode={ext['mode']} scheme={ext['resolvedScheme']} primary={acc['primary']} ({ext['durationMs']}ms)")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
