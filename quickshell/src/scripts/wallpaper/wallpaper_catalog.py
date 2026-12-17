#!/usr/bin/env python3
"""Fast local wallpaper catalog scanner & two-tier thumbnail generator for Quickshell."""

from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from PIL import Image, ImageOps


CACHE_ROOT = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "quickshell"
THUMB_DIR = CACHE_ROOT / "wallpaper_picker_thumbs"
INDEX_PATH = CACHE_ROOT / "wallpaper_catalog_index.json"
MAX_THUMB_FILES = 1400

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp"}
VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".avi", ".mov"}
MEDIA_EXTS = IMAGE_EXTS | VIDEO_EXTS

CATEGORY_KEYWORDS = {
    "cyberpunk": [
        "cyberpunk", "cyber", "neon", "lucy", "edgerunner", "synthwave", "scifi",
        "sci-fi", "glitch", "mecha", "futuristic", "blade", "akira", "android",
    ],
    "anime": [
        "anime", "manga", "gojo", "itachi", "madara", "raiden", "nier", "2b", "9s",
        "dandadan", "limbus", "solo-leveling", "solo_leveling", "waifu", "moewalls",
        "zoro", "sancho", "oni", "vampire", "miku", "otaku", "chibi", "iuno", "zi-ling",
    ],
    "architecture": [
        "architecture", "temple", "shrine", "city", "street", "building", "bridge",
        "tower", "cathedral", "palace", "coffee-shop", "train", "tokyo", "station",
        "urban", "castle", "ruins", "room", "interior",
    ],
    "nature": [
        "nature", "forest", "snow", "river", "sea", "seaside", "ocean", "mountain",
        "sky", "sunset", "sunrise", "garden", "landscape", "tree", "autumn", "rain",
        "night sky", "night-sky", "stars", "flower", "waterfall", "valley", "winter",
    ],
    "abstract": [
        "abstract", "lotus", "fractal", "geometry", "geometric", "wave", "spiral",
        "gradient", "smoke", "liquid", "nebula", "cosmos", "space", "galaxy", "aurora",
    ],
    "minimal": [
        "minimal", "minimalist", "clean", "simple", "monochrome", "solid", "flat",
        "silhouette", "matte",
    ],
}


def atomic_write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh)
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def load_index() -> dict[str, Any]:
    try:
        if INDEX_PATH.exists():
            data = json.loads(INDEX_PATH.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def compute_aspect(w: int, h: int) -> str:
    if w <= 0 or h <= 0:
        return "16:9"
    ratio = w / h
    common = [
        (16 / 9, "16:9"),
        (16 / 10, "16:10"),
        (21 / 9, "21:9"),
        (32 / 9, "32:9"),
        (4 / 3, "4:3"),
        (3 / 2, "3:2"),
        (1.0, "1:1"),
        (9 / 16, "9:16"),
    ]
    for ref, label in common:
        if abs(ratio - ref) <= 0.045:
            return label
    g = math.gcd(w, h)
    return f"{w // g}:{h // g}"


def clean_title(path: Path, source_tag: str) -> str:
    stem = path.stem
    m = re.fullmatch(r"anime_dark_4k_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})", stem)
    if m:
        return f"ARCHIVE {m.group(2)}-{m.group(3)} · {m.group(4)}:{m.group(5)}"
    name = re.sub(r"[._-](?:\d{3,4}x\d{3,4}|1080p?|2160p?|4k)", "", stem, flags=re.I)
    name = re.sub(r"[-_](?:moewalls|wallpaperwaifu)[-_]com", "", name, flags=re.I)
    name = re.sub(r"[-_]+", " ", name).strip()
    if not name:
        name = stem
    return name[:52].upper()


def classify_category(path: Path, root_dir: Path, source_tag: str) -> str:
    try:
        rel_parts = [p.lower() for p in path.relative_to(root_dir).parts[:-1]]
    except ValueError:
        rel_parts = []
    combined = " ".join(rel_parts + [path.stem.lower()])
    for cat, words in CATEGORY_KEYWORDS.items():
        if any(w in combined for w in words):
            return cat
    if source_tag == "backups":
        return "anime"
    return "abstract" if "wallhaven" in combined else "anime"


def probe_media_metadata(path: Path, is_video: bool) -> tuple[int, int, float]:
    if not is_video:
        with Image.open(path) as img:
            w, h = img.size
            exif = img.getexif()
            orient = exif.get(274, 1) if exif else 1
            if orient in (5, 6, 7, 8):
                w, h = h, w
            if w <= 0 or h <= 0:
                raise ValueError("Zero image dimensions")
            return int(w), int(h), 0.0

    res = subprocess.run(
        [
            "ffprobe", "-v", "error", "-select_streams", "v:0",
            "-show_entries", "stream=width,height",
            "-show_entries", "format=duration",
            "-of", "json", str(path),
        ],
        capture_output=True,
        text=True,
        timeout=4.0,
    )
    if res.returncode != 0:
        raise ValueError("ffprobe failed")
    info = json.loads(res.stdout or "{}")
    streams = info.get("streams") or []
    if not streams:
        raise ValueError("No video stream")
    w = int(streams[0].get("width") or 0)
    h = int(streams[0].get("height") or 0)
    if w <= 0 or h <= 0:
        raise ValueError("Zero video dimensions")
    dur = float((info.get("format") or {}).get("duration") or 0.0)
    return w, h, dur


def display_path(path: Path) -> str:
    home = str(Path.home())
    s = str(path)
    if s.startswith(home + "/"):
        return "~/" + s[len(home) + 1:]
    return s


def scan_catalog(custom_dirs: list[str]) -> dict[str, Any]:
    roots: list[tuple[Path, str]] = []
    seen_roots: set[Path] = set()

    def add_root(raw: Path, tag: str) -> None:
        exp = raw.expanduser()
        if not exp.exists() or not exp.is_dir():
            return
        res = exp.resolve()
        # Keep separate root tags even if symlinked, but avoid exact duplicate dir+tag
        roots.append((exp, tag))
        seen_roots.add(res)

    add_root(Path.home() / "Bilder/Wallpapers", "wallpapers")
    pic_walls = Path.home() / "Pictures/Wallpapers"
    if pic_walls.exists() and pic_walls.resolve() not in seen_roots:
        add_root(pic_walls, "wallpapers")
    add_root(Path.home() / ".cache/wallpaper_backups", "backups")
    for cdir in custom_dirs:
        if cdir.strip():
            add_root(Path(cdir.strip()), "custom")

    prev_index = load_index()
    next_index: dict[str, Any] = {}
    items_by_resolved: dict[str, dict[str, Any]] = {}
    pending_probes: list[tuple[str, Path, bool, int, int]] = []

    for root_path, source_tag in roots:
        try:
            walk_iter = root_path.rglob("*")
        except OSError:
            continue
        for entry in walk_iter:
            try:
                if not entry.is_file():
                    continue
                suffix = entry.suffix.lower()
                if suffix not in MEDIA_EXTS:
                    continue
                resolved = entry.resolve()
                res_key = str(resolved)
                if res_key in items_by_resolved:
                    if source_tag not in items_by_resolved[res_key]["sources"]:
                        items_by_resolved[res_key]["sources"].append(source_tag)
                    continue

                st = resolved.stat()
                if st.st_size <= 0:
                    continue

                is_video = suffix in VIDEO_EXTS
                cached = prev_index.get(res_key)
                item_id = hashlib.sha256(res_key.encode("utf-8")).hexdigest()[:16]
                thumb_key = hashlib.sha256(
                    f"{res_key}|{st.st_mtime_ns}|{st.st_size}".encode("utf-8")
                ).hexdigest()[:16]

                t320 = THUMB_DIR / f"{thumb_key}_320.jpg"
                t960 = THUMB_DIR / f"{thumb_key}_1440.jpg"
                fmt = suffix.lstrip(".").upper()
                if fmt == "JPG":
                    fmt = "JPEG"

                category = classify_category(entry, root_path, source_tag)
                title = clean_title(entry, source_tag)

                if (
                    cached
                    and cached.get("mtimeNs") == st.st_mtime_ns
                    and cached.get("size") == st.st_size
                    and int(cached.get("width", 0)) > 0
                    and int(cached.get("height", 0)) > 0
                ):
                    w = int(cached["width"])
                    h = int(cached["height"])
                    dur = float(cached.get("durationSec") or 0.0)
                    record = dict(cached)
                else:
                    w, h, dur = 0, 0, 0.0
                    record = None
                    pending_probes.append((res_key, resolved, is_video, st.st_mtime_ns, st.st_size))

                item = {
                    "id": item_id,
                    "thumbKey": thumb_key,
                    "path": res_key,
                    "displayPath": display_path(entry),
                    "fileName": entry.name,
                    "title": title,
                    "format": fmt,
                    "isVideo": is_video,
                    "width": w,
                    "height": h,
                    "aspect": compute_aspect(w, h) if w > 0 else "16:9",
                    "durationSec": dur,
                    "mtime": int(st.st_mtime),
                    "fileSize": int(st.st_size),
                    "category": category,
                    "sources": [source_tag],
                    "thumb320": str(t320) if (t320.is_file() and t320.stat().st_size > 0) else "",
                    "thumb960": str(t960) if (t960.is_file() and t960.stat().st_size > 0) else "",
                }
                items_by_resolved[res_key] = item
                if record is not None:
                    next_index[res_key] = record
            except OSError:
                continue

    if pending_probes:
        def _probe_task(task: tuple[str, Path, bool, int, int]) -> tuple[str, int, int, float, int, int] | None:
            rkey, rpath, is_vid, m_ns, sz = task
            try:
                pw, ph, pdur = probe_media_metadata(rpath, is_vid)
                return (rkey, pw, ph, pdur, m_ns, sz)
            except Exception:
                return None

        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            for out in pool.map(_probe_task, pending_probes):
                if out is None:
                    continue
                rkey, pw, ph, pdur, m_ns, sz = out
                item = items_by_resolved.get(rkey)
                if item:
                    item["width"] = pw
                    item["height"] = ph
                    item["aspect"] = compute_aspect(pw, ph)
                    item["durationSec"] = round(pdur, 1)
                    next_index[rkey] = {
                        "mtimeNs": m_ns,
                        "size": sz,
                        "width": pw,
                        "height": ph,
                        "durationSec": round(pdur, 1),
                    }
        # Drop unreadable/corrupt items from final catalog
        for rkey, *_ in pending_probes:
            if rkey not in next_index and rkey in items_by_resolved:
                items_by_resolved.pop(rkey, None)

    atomic_write_json(INDEX_PATH, next_index)

    items = list(items_by_resolved.values())
    # Default stable ordering: local curated/video library first (newest mtime), then newest backups
    items.sort(key=lambda x: (0 if "custom" in x["sources"] else (1 if "wallpapers" in x["sources"] else 2), -x["mtime"], x["fileName"].lower()))

    return {
        "ok": True,
        "count": len(items),
        "items": items,
    }


def save_resized_jpeg(img: Image.Image, dest: Path, max_dim: int, quality: int) -> None:
    copy_img = img.copy()
    if max(copy_img.size) > max_dim:
        copy_img.thumbnail((max_dim, max_dim), Image.Resampling.LANCZOS)
    if copy_img.mode != "RGB":
        copy_img = copy_img.convert("RGB")
    fd, tmp_name = tempfile.mkstemp(prefix=f".{dest.name}.", dir=str(dest.parent))
    os.close(fd)
    try:
        copy_img.save(tmp_name, format="JPEG", quality=quality, optimize=True)
        os.replace(tmp_name, dest)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def build_item_thumbs(req: dict[str, Any]) -> dict[str, Any] | None:
    item_id = str(req.get("id") or "")
    thumb_key = str(req.get("thumbKey") or "")
    raw_path = Path(str(req.get("path") or ""))
    is_video = bool(req.get("isVideo"))
    if not item_id or not thumb_key or not raw_path.is_file():
        return None

    THUMB_DIR.mkdir(parents=True, exist_ok=True)
    t320 = THUMB_DIR / f"{thumb_key}_320.jpg"
    t960 = THUMB_DIR / f"{thumb_key}_1440.jpg"
    need_320 = not (t320.is_file() and t320.stat().st_size > 0)
    need_960 = not (t960.is_file() and t960.stat().st_size > 0)
    if not need_320 and not need_960:
        return {"ok": True, "id": item_id, "thumb320": str(t320), "thumb960": str(t960)}

    tmp_frame: Path | None = None
    try:
        src_img_path = raw_path
        if is_video:
            fd, tmp_name = tempfile.mkstemp(prefix=".vidframe_", suffix=".jpg", dir=str(THUMB_DIR))
            os.close(fd)
            tmp_frame = Path(tmp_name)
            res = subprocess.run(
                ["ffmpeg", "-y", "-ss", "0.5", "-i", str(raw_path), "-vframes", "1", "-q:v", "2", str(tmp_frame)],
                capture_output=True,
                timeout=6.0,
            )
            if res.returncode != 0 or not tmp_frame.is_file() or tmp_frame.stat().st_size == 0:
                res = subprocess.run(
                    ["ffmpeg", "-y", "-i", str(raw_path), "-vframes", "1", "-q:v", "2", str(tmp_frame)],
                    capture_output=True,
                    timeout=6.0,
                )
            if res.returncode != 0 or not tmp_frame.is_file() or tmp_frame.stat().st_size == 0:
                return {"ok": False, "id": item_id, "error": f"Failed frame extraction for {raw_path.name}"}
            src_img_path = tmp_frame

        with Image.open(src_img_path) as raw:
            transposed = ImageOps.exif_transpose(raw)
            if need_960:
                save_resized_jpeg(transposed, t960, 1440, 90)
            if need_320:
                save_resized_jpeg(transposed, t320, 320, 82)
        return {"ok": True, "id": item_id, "thumb320": str(t320), "thumb960": str(t960)}
    except Exception as exc:
        return {"ok": False, "id": item_id, "error": str(exc)[:180]}
    finally:
        if tmp_frame is not None:
            tmp_frame.unlink(missing_ok=True)


def prune_thumb_cache() -> None:
    if not THUMB_DIR.exists():
        return
    try:
        files = [p for p in THUMB_DIR.glob("*.jpg") if p.is_file()]
        if len(files) <= MAX_THUMB_FILES:
            return
        files.sort(key=lambda p: p.stat().st_mtime)
        for victim in files[: len(files) - MAX_THUMB_FILES]:
            victim.unlink(missing_ok=True)
    except OSError:
        pass


def main() -> int:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd", required=True)
    scan_p = sub.add_parser("scan")
    scan_p.add_argument("--custom-dir", action="append", default=[])
    sub.add_parser("thumbs")
    args = parser.parse_args()

    if args.cmd == "scan":
        try:
            print(json.dumps(scan_catalog(args.custom_dir), ensure_ascii=False))
            return 0
        except Exception as exc:
            print(json.dumps({"ok": False, "error": str(exc)}))
            return 1

    try:
        reqs = json.loads(sys.stdin.read() or "[]")
        if not isinstance(reqs, list):
            return 1
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            for res in pool.map(build_item_thumbs, reqs):
                if res is not None:
                    print(json.dumps(res, ensure_ascii=False), flush=True)
        prune_thumb_cache()
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), flush=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
