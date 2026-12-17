#!/usr/bin/env python3
import argparse
import concurrent.futures
import hashlib
import json
import math
import os
from pathlib import Path
import random
import re
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request
from PIL import Image

CONFIG_PATH = Path.home() / ".config/quickshell/config.json"
IMAGE_EXTS = (".jpg", ".jpeg", ".png", ".webp", ".bmp")


def _configured_active_wallpaper():
    try:
        if CONFIG_PATH.is_file():
            data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            raw = str(((data.get("background") or {}).get("wallpaperPath")) or "").strip()
            if raw:
                return os.path.expanduser(raw)
    except Exception:
        pass
    return ""


def _compute_aspect(width, height):
    if width <= 0 or height <= 0:
        return "16:9"
    g = math.gcd(width, height)
    aw, ah = width // g, height // g
    if aw <= 32 and ah <= 32:
        return f"{aw}:{ah}"
    ratio = width / float(height)
    known = [(16, 9), (16, 10), (21, 9), (32, 9), (4, 3), (3, 2), (1, 1), (9, 16)]
    best = min(known, key=lambda pair: abs(ratio - (pair[0] / float(pair[1]))))
    return f"{best[0]}:{best[1]}"


def _extract_title_from_url(url, idx):
    try:
        name = Path(urllib.parse.urlparse(url).path).stem
        name = re.sub(r"^wallhaven-", "Wallhaven ", name, flags=re.I)
        name = re.sub(r"konachan\.com\s*[-_]\s*\d+\s*", "Konachan ", name, flags=re.I)
        name = re.sub(r"[-_]+", " ", urllib.parse.unquote(name)).strip()
        if name:
            return name[:64]
    except Exception:
        pass
    return f"Retro Anime #{idx}"


def calculate_sha256(file_path):
    """
    Calculates the SHA-256 hash of a file.
    """
    if not file_path or not os.path.exists(file_path):
        return None
    sha256 = hashlib.sha256()
    try:
        with open(file_path, 'rb') as f:
            while chunk := f.read(8192):
                sha256.update(chunk)
        return sha256.hexdigest()
    except Exception as e:
        print(f"Warning: Failed to calculate SHA-256 for {file_path}: {e}", file=sys.stderr)
        return None


def _collect_existing_hashes(extra_dirs=None):
    hashes = set()
    active = _configured_active_wallpaper()
    if active and os.path.isfile(active):
        h = calculate_sha256(active)
        if h:
            hashes.add(h)
    dirs = [os.path.expanduser("~/.cache/wallpaper_backups")]
    if extra_dirs:
        dirs.extend(extra_dirs)
    for d in dirs:
        if not d or not os.path.isdir(d):
            continue
        for filename in os.listdir(d):
            if not filename.lower().endswith(IMAGE_EXTS):
                continue
            fp = os.path.join(d, filename)
            if os.path.isfile(fp):
                h = calculate_sha256(fp)
                if h:
                    hashes.add(h)
    return hashes


def is_dark_image(image_path, threshold=130, quiet=False):
    """
    Checks if the image is suitable for dark/vibrant desktop themes.
    Calculates average relative luminance (L = 0.299*R + 0.587*G + 0.114*B).
    Returns True if avg_luminance < threshold.
    """
    try:
        with Image.open(image_path) as img:
            if img.mode != 'RGB':
                img = img.convert('RGB')
            small_img = img.resize((100, 100))
            img_bytes = small_img.tobytes()
            total_luminance = 0

            for i in range(0, len(img_bytes), 3):
                r = img_bytes[i]
                g = img_bytes[i+1]
                b = img_bytes[i+2]
                luminance = 0.299 * r + 0.587 * g + 0.114 * b
                total_luminance += luminance

            num_pixels = len(img_bytes) // 3
            avg_luminance = total_luminance / num_pixels
            if not quiet:
                print(f"  - Calculated average image luminance: {avg_luminance:.2f}")
            return avg_luminance < threshold
    except Exception as e:
        if not quiet:
            print(f"Warning: Failed to check image brightness: {e}", file=sys.stderr)
        return True


def is_unique_wallpaper(image_path, output_path, backup_dir):
    """
    Checks if the downloaded image is unique by comparing SHA-256 hashes.
    """
    candidate_hash = calculate_sha256(image_path)
    if not candidate_hash:
        return True

    print(f"  - Candidate SHA-256: {candidate_hash}")

    active_wall_path = _configured_active_wallpaper()
    if active_wall_path and os.path.exists(active_wall_path):
        current_hash = calculate_sha256(active_wall_path)
        if current_hash == candidate_hash:
            print("  - Duplicate detected: matches current active wallpaper.")
            return False

    if output_path and os.path.exists(output_path) and output_path != active_wall_path:
        out_hash = calculate_sha256(output_path)
        if out_hash == candidate_hash:
            print("  - Duplicate detected: matches output path wallpaper.")
            return False

    if os.path.exists(backup_dir):
        for filename in os.listdir(backup_dir):
            file_path = os.path.join(backup_dir, filename)
            if os.path.isfile(file_path):
                if filename.lower().endswith(IMAGE_EXTS):
                    existing_hash = calculate_sha256(file_path)
                    if existing_hash == candidate_hash:
                        print(f"  - Duplicate detected: matches backup image {filename}.")
                        return False

    return True


def fetch_retro_anime_urls(quiet=False):
    """
    Scrapes Wallhaven and Konachan specifically for Retro Anime wallpapers.
    """
    queries = [
        "retro anime",
        "90s anime",
        "retro anime aesthetic",
        "retro artstyle",
        "cyberpunk anime retro",
        "synthwave anime",
        "lo-fi retro anime",
        "vintage anime"
    ]
    query = random.choice(queries)
    headers = {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
    }

    urls = []

    # 1. Query Wallhaven API (Category: Anime 010, SFW 100, Widescreen 16x9/16x10/21x9)
    try:
        wallhaven_url = f"https://wallhaven.cc/api/v1/search?q={urllib.parse.quote(query)}&categories=010&purity=100&sorting=random&ratios=16x9,16x10,21x9"
        if not quiet:
            print(f"Scouring Wallhaven for Retro Anime ({query})...")
        req = urllib.request.Request(wallhaven_url, headers=headers)
        with urllib.request.urlopen(req, timeout=10) as response:
            data = json.loads(response.read().decode('utf-8'))
            if data.get('data'):
                found_urls = [item['path'] for item in data['data'] if 'path' in item]
                urls.extend(found_urls)
    except Exception as e:
        if not quiet:
            print(f"Wallhaven fetch warning: {e}", file=sys.stderr)

    # 2. Query Konachan API (Safe rating, retro tags)
    try:
        page = random.randint(1, 50)
        konachan_url = f"https://konachan.net/post.json?tags=rating:safe+retro_artstyle&limit=25&page={page}"
        if not quiet:
            print("Scouring Konachan for Retro Anime wallpapers...")
        req = urllib.request.Request(konachan_url, headers=headers)
        with urllib.request.urlopen(req, timeout=10) as response:
            data = json.loads(response.read().decode('utf-8'))
            if isinstance(data, list):
                found_urls = [item['file_url'] for item in data if 'file_url' in item]
                urls.extend(found_urls)
    except Exception as e:
        if not quiet:
            print(f"Konachan fetch warning: {e}", file=sys.stderr)

    # 3. Fallback query if list is short
    if len(urls) < 10:
        try:
            wallhaven_url_fallback = "https://wallhaven.cc/api/v1/search?q=anime&categories=010&purity=100&sorting=random&ratios=16x9,16x10,21x9"
            req = urllib.request.Request(wallhaven_url_fallback, headers=headers)
            with urllib.request.urlopen(req, timeout=10) as response:
                data = json.loads(response.read().decode('utf-8'))
                if data.get('data'):
                    urls.extend([item['path'] for item in data['data'] if 'path' in item])
        except Exception:
            pass

    seen = set()
    unique_urls = []
    for u in urls:
        lu = u.lower().split("?")[0]
        if lu.endswith(IMAGE_EXTS) and u not in seen:
            seen.add(u)
            unique_urls.append(u)

    random.shuffle(unique_urls)
    return unique_urls


def _prune_batch_dir(batch_dir: Path, max_keep: int = 24):
    try:
        active = _configured_active_wallpaper()
        active_res = str(Path(active).resolve()) if active and os.path.exists(active) else ""
        files = [p for p in batch_dir.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTS]
        if len(files) <= max_keep:
            return
        files.sort(key=lambda p: p.stat().st_mtime)
        excess = len(files) - max_keep
        removed = 0
        for p in files:
            if removed >= excess:
                break
            try:
                if active_res and str(p.resolve()) == active_res:
                    continue
                p.unlink()
                removed += 1
            except OSError:
                pass
    except OSError:
        pass


def run_batch_mode(batch_dir_raw: str, count: int) -> int:
    batch_dir = Path(os.path.expanduser(batch_dir_raw))
    batch_dir.mkdir(parents=True, exist_ok=True)
    _prune_batch_dir(batch_dir, max_keep=24)

    urls = fetch_retro_anime_urls(quiet=True)
    if len(urls) < count * 2:
        extra = fetch_retro_anime_urls(quiet=True)
        seen = set(urls)
        for u in extra:
            if u not in seen:
                seen.add(u)
                urls.append(u)

    if not urls:
        print(json.dumps({"ok": False, "error": "Could not fetch online anime wallpapers (check network connection)."}), flush=True)
        return 1

    seen_hashes = _collect_existing_hashes([str(batch_dir)])
    hash_lock = threading.Lock()
    accept_lock = threading.Lock()
    accepted_count = 0
    stop_event = threading.Event()
    headers = {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
    }

    def process_candidate(args_pair):
        nonlocal accepted_count
        idx, img_url = args_pair
        if stop_event.is_set():
            return None
        fd, tmp_name = tempfile.mkstemp(prefix=".fetch_", dir=str(batch_dir))
        os.close(fd)
        tmp_path = Path(tmp_name)
        try:
            req = urllib.request.Request(img_url, headers=headers)
            with urllib.request.urlopen(req, timeout=14) as resp, open(tmp_path, "wb") as out:
                out.write(resp.read())

            if stop_event.is_set():
                return None

            with Image.open(tmp_path) as im:
                pil_fmt = (im.format or "JPEG").upper()
                if pil_fmt not in ("JPEG", "PNG", "WEBP", "BMP"):
                    return None
                if getattr(im, "is_animated", False):
                    return None
                w, h = im.size
                if w < 640 or h < 360:
                    return None

            if not is_dark_image(str(tmp_path), threshold=135, quiet=True):
                return None

            sha = calculate_sha256(str(tmp_path))
            if not sha:
                return None

            with hash_lock:
                if sha in seen_hashes:
                    return None
                seen_hashes.add(sha)

            ext_map = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp", "BMP": ".bmp"}
            ext = ext_map.get(pil_fmt, ".jpg")
            dest_name = f"retro_anime_{sha[:16]}{ext}"
            dest_path = batch_dir / dest_name
            os.replace(tmp_path, dest_path)

            st = dest_path.stat()
            thumb_key = hashlib.sha256(
                f"{dest_path}|{st.st_mtime_ns}|{st.st_size}".encode("utf-8")
            ).hexdigest()[:16]
            source_host = "wallhaven" if "wallhaven" in img_url else "konachan"
            item = {
                "id": sha[:16],
                "thumbKey": thumb_key,
                "path": str(dest_path),
                "displayPath": f"web://{source_host}/{dest_name}",
                "fileName": dest_name,
                "title": _extract_title_from_url(img_url, idx + 1),
                "format": pil_fmt,
                "isVideo": False,
                "width": w,
                "height": h,
                "aspect": _compute_aspect(w, h),
                "durationSec": 0.0,
                "mtime": int(st.st_mtime),
                "fileSize": int(st.st_size),
                "category": "anime",
                "sources": ["random-web"],
                "thumb320": "",
                "thumb960": "",
            }

            with accept_lock:
                if accepted_count >= count:
                    try:
                        dest_path.unlink()
                    except OSError:
                        pass
                    return None
                accepted_count += 1
                print(json.dumps({"ok": True, "item": item}), flush=True)
                if accepted_count >= count:
                    stop_event.set()
            return item
        except Exception:
            return None
        finally:
            if tmp_path.exists():
                try:
                    tmp_path.unlink()
                except OSError:
                    pass

    candidates = list(enumerate(urls[: max(24, count * 4)]))
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(process_candidate, pair) for pair in candidates]
        for fut in concurrent.futures.as_completed(futures):
            _ = fut.result()
            if accepted_count >= count:
                stop_event.set()
                break

    if accepted_count == 0:
        print(json.dumps({"ok": False, "error": "No suitable dark anime images returned by online sources."}), flush=True)
        return 1
    return 0


def main():
    parser = argparse.ArgumentParser(description="Fetch retro dark anime wallpapers")
    parser.add_argument("output_path", nargs="?", help="Output image path for single-download mode")
    parser.add_argument("--batch-dir", default="", help="Download a batch into directory and emit NDJSON items")
    parser.add_argument("--count", type=int, default=6, help="Number of wallpapers in batch mode")
    args = parser.parse_args()

    if args.batch_dir:
        sys.exit(run_batch_mode(args.batch_dir, max(1, min(16, args.count))))

    if not args.output_path:
        parser.print_help()
        sys.exit(1)

    output_path = os.path.expanduser(args.output_path)
    temp_path = output_path + ".tmp"
    backup_dir = os.path.expanduser("~/.cache/wallpaper_backups")

    candidate_urls = fetch_retro_anime_urls()
    if not candidate_urls:
        print("Error: Could not retrieve any retro anime wallpaper URLs.", file=sys.stderr)
        sys.exit(1)

    headers = {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
    }

    max_attempts = 15
    for attempt, img_url in enumerate(candidate_urls[:max_attempts]):
        print(f"Attempt {attempt + 1}/{max_attempts}: Downloading {img_url}")
        try:
            req_img = urllib.request.Request(img_url, headers=headers)
            with urllib.request.urlopen(req_img, timeout=15) as response, open(temp_path, 'wb') as out_file:
                out_file.write(response.read())

            if is_dark_image(temp_path, threshold=130):
                if is_unique_wallpaper(temp_path, output_path, backup_dir):
                    print("  - Candidate accepted: Image is Retro Anime and unique.")
                    if os.path.exists(output_path):
                        os.remove(output_path)
                    os.rename(temp_path, output_path)
                    print("Download completed successfully.")
                    sys.exit(0)
                else:
                    print("  - Candidate rejected: Image is a duplicate.")
            else:
                print("  - Candidate rejected: Image is too bright.")

            if os.path.exists(temp_path):
                os.remove(temp_path)
        except Exception as e:
            print(f"  - Error on attempt {attempt + 1}: {e}", file=sys.stderr)
            if os.path.exists(temp_path):
                os.remove(temp_path)
            continue

    # Fallback to last downloaded temp if retries exhausted
    if os.path.exists(temp_path):
        if os.path.exists(output_path):
            os.remove(output_path)
        os.rename(temp_path, output_path)
        print("Fallback candidate accepted.")
        sys.exit(0)
    else:
        print("Error: Exceeded max retries without successfully saving image.", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
