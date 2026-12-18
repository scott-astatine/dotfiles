#!/usr/bin/env python3
"""Lightweight filesystem inspection, device telemetry, and file-ops helper for Quickshell FileExplorer."""

from __future__ import annotations

import datetime
import hashlib
import html
import io
import json
import mimetypes
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path
from typing import Any
from urllib.parse import unquote


TEXT_EXTENSIONS = {
    ".txt", ".md", ".markdown", ".rst", ".log", ".json", ".jsonc", ".yaml", ".yml",
    ".toml", ".ini", ".conf", ".cfg", ".env", ".qml", ".js", ".ts", ".jsx", ".tsx",
    ".py", ".lua", ".sh", ".bash", ".fish", ".zsh", ".c", ".cpp", ".h", ".hpp",
    ".rs", ".go", ".java", ".kt", ".css", ".scss", ".html", ".xml", ".svg",
    ".sql", ".nix", ".desktop", ".service", ".gitignore", ".editorconfig",
}

IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".ico", ".svg", ".avif"}
ARCHIVE_EXTENSIONS = {".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".zst", ".7z", ".rar"}
AUDIO_EXTENSIONS = {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a", ".aac"}
VIDEO_EXTENSIONS = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v"}
PDF_EXTENSIONS = {".pdf"}


def format_size(size: int | float) -> str:
    value = float(size)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024.0 or unit == "TB":
            if unit == "B":
                return f"{int(value)} B"
            return f"{value:.1f} {unit}"
        value /= 1024.0
    return f"{size} B"


def format_timestamp(ts: float) -> str:
    dt = datetime.datetime.fromtimestamp(ts)
    now = datetime.datetime.now()
    today = now.date()
    d = dt.date()
    if d == today:
        return f"Today, {dt.strftime('%H:%M')}"
    if d == today - datetime.timedelta(days=1):
        return f"Yesterday, {dt.strftime('%H:%M')}"
    if dt.year == now.year:
        return dt.strftime("%b %d, %H:%M")
    return dt.strftime("%b %d, %Y %H:%M")


def get_image_dimensions(path: Path) -> str:
    ext = path.suffix.lower()
    try:
        with path.open("rb") as f:
            head = f.read(64)
            if ext == ".png" and head[:8] == b"\x89PNG\r\n\x1a\n" and len(head) >= 24:
                w, h = struct.unpack(">II", head[16:24])
                return f"{w} x {h}"
            if ext == ".gif" and head[:6] in (b"GIF87a", b"GIF89a") and len(head) >= 10:
                w, h = struct.unpack("<HH", head[6:10])
                return f"{w} x {h}"
            if ext == ".bmp" and head[:2] == b"BM" and len(head) >= 26:
                w, h = struct.unpack("<ii", head[18:26])
                return f"{abs(w)} x {abs(h)}"
            if ext in (".jpg", ".jpeg"):
                f.seek(0)
                data = f.read(131072)
                idx = 2
                while idx + 9 < len(data):
                    if data[idx] != 0xFF:
                        idx += 1
                        continue
                    marker = data[idx + 1]
                    if marker in (0xC0, 0xC1, 0xC2, 0xC3):
                        h, w = struct.unpack(">HH", data[idx + 5 : idx + 9])
                        return f"{w} x {h}"
                    if marker in (0xD8, 0xD9, 0x01) or (0xD0 <= marker <= 0xD7):
                        idx += 2
                    else:
                        if idx + 4 > len(data):
                            break
                        seg_len = struct.unpack(">H", data[idx + 2 : idx + 4])[0]
                        idx += 2 + seg_len
            if ext == ".webp" and head[:4] == b"RIFF" and head[8:12] == b"WEBP":
                chunk = head[12:16]
                if chunk == b"VP8X" and len(head) >= 30:
                    w = 1 + int.from_bytes(head[24:27], "little")
                    h = 1 + int.from_bytes(head[27:30], "little")
                    return f"{w} x {h}"
                if chunk == b"VP8 " and len(head) >= 30:
                    w, h = struct.unpack("<HH", head[26:30])
                    return f"{w & 0x3FFF} x {h & 0x3FFF}"
                if chunk == b"VP8L" and len(head) >= 25:
                    b0, b1, b2, b3 = head[21:25]
                    w = 1 + (((b1 & 0x3F) << 8) | b0)
                    h = 1 + (((b3 & 0x0F) << 10) | (b2 << 2) | ((b1 & 0xC0) >> 6))
                    return f"{w} x {h}"
    except OSError:
        pass
    return ""


def is_probably_text(path: Path) -> bool:
    ext = path.suffix.lower()
    if ext in TEXT_EXTENSIONS:
        return True
    name = path.name.lower()
    if name in {"makefile", "dockerfile", "license", "readme", "cmakelists.txt", "pkgbuild"}:
        return True
    try:
        with path.open("rb") as f:
            chunk = f.read(2048)
        if not chunk:
            return True
        if b"\x00" in chunk:
            return False
        chunk.decode("utf-8")
        return True
    except (OSError, UnicodeDecodeError):
        return False


def token_color_for(ttype: Any) -> str:
    s = str(ttype)
    if s.startswith("Token.Comment"):
        return "#8A80B8"
    if s.startswith(("Token.Keyword.Type", "Token.Name.Builtin")):
        return "#38BDF8"
    if s.startswith(("Token.Keyword", "Token.Operator.Word")):
        return "#C084FC"
    if s.startswith(("Token.Literal.String", "Token.String")):
        return "#34D399"
    if s.startswith(("Token.Literal.Number", "Token.Number")):
        return "#FBBF24"
    if s.startswith(("Token.Name.Function", "Token.Name.Class", "Token.Name.Namespace")):
        return "#67E8F9"
    if s.startswith(("Token.Name.Tag", "Token.Name.Attribute", "Token.Name.Decorator")):
        return "#F472B6"
    if s.startswith(("Token.Operator", "Token.Punctuation")):
        return "#C4BAE8"
    if s.startswith("Token.Error"):
        return "#FB7185"
    return ""


def highlight_code_lines(filename: str, preview_text: str) -> tuple[list[str], str]:
    raw_lines = preview_text.splitlines()
    if not raw_lines:
        return [], ""

    try:
        from pygments import lex
        from pygments.lexers import TextLexer, get_lexer_for_filename
        from pygments.util import ClassNotFound

        try:
            lexer = get_lexer_for_filename(filename, preview_text, stripnl=False)
        except ClassNotFound:
            lexer = TextLexer(stripnl=False)

        html_lines: list[list[str]] = [[]]
        for ttype, value in lex(preview_text, lexer):
            color = token_color_for(ttype)
            parts = value.split("\n")
            for idx, part in enumerate(parts):
                if idx > 0:
                    html_lines.append([])
                if not part:
                    continue
                esc = html.escape(part)
                if color:
                    html_lines[-1].append(f'<span style="color:{color};">{esc}</span>')
                else:
                    html_lines[-1].append(esc)

        joined_lines = ["".join(segs) if segs else " " for segs in html_lines[: len(raw_lines)]]
    except Exception:
        joined_lines = [html.escape(ln) if ln else " " for ln in raw_lines]

    snippet_body = "\n".join(joined_lines[:35])
    snippet_html = f'<pre style="margin:0;white-space:pre;">{snippet_body}</pre>'
    return joined_lines, snippet_html


def read_text_preview(path: Path, max_lines: int = 400, max_bytes: int = 65536) -> tuple[str, int, bool]:
    try:
        with path.open("rb") as f:
            raw = f.read(max_bytes)
        text = raw.decode("utf-8", errors="replace")
        lines = text.splitlines()
        total_lines = len(lines)
        truncated = len(lines) > max_lines or len(raw) == max_bytes
        if len(raw) == max_bytes:
            try:
                with path.open("rb") as f2:
                    total_lines = sum(1 for _ in f2)
            except OSError:
                pass
        preview = "\n".join(lines[:max_lines])
        return preview, total_lines, truncated
    except OSError:
        return "", 0, False


def read_archive_entries(path: Path, limit: int = 80) -> list[dict[str, Any]]:
    entries: list[dict[str, Any]] = []
    name_lower = path.name.lower()
    try:
        if name_lower.endswith(".zip"):
            with zipfile.ZipFile(path, "r") as zf:
                for info in zf.infolist()[:limit]:
                    entries.append({
                        "name": info.filename,
                        "isDir": info.is_dir(),
                        "size": "" if info.is_dir() else format_size(info.file_size),
                    })
                return entries
        if any(name_lower.endswith(s) for s in (".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tar.xz")):
            with tarfile.open(path, "r:*") as tf:
                for idx, member in enumerate(tf):
                    if idx >= limit:
                        break
                    entries.append({
                        "name": member.name,
                        "isDir": member.isdir(),
                        "size": "" if member.isdir() else format_size(member.size),
                    })
                return entries
        if shutil.which("7z"):
            res = subprocess.run(
                ["7z", "l", "-ba", str(path)],
                capture_output=True,
                text=True,
                timeout=2,
            )
            if res.returncode == 0:
                for line in res.stdout.splitlines()[:limit]:
                    parts = line.split(None, 5)
                    if len(parts) >= 5:
                        entries.append({
                            "name": parts[-1],
                            "isDir": "D" in parts[2] if len(parts) > 2 else False,
                            "size": "",
                        })
                return entries
    except Exception:
        pass
    return entries


def parse_user_dirs(home: Path) -> dict[str, Path]:
    mapping: dict[str, Path] = {}
    cfg = Path(os.environ.get("XDG_CONFIG_HOME", home / ".config")) / "user-dirs.dirs"
    if not cfg.exists():
        return mapping
    try:
        for raw_line in cfg.read_text(encoding="utf-8", errors="ignore").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            val = val.strip().strip('"').strip("'")
            val = val.replace("$HOME", str(home))
            resolved = Path(val).expanduser()
            mapping[key.strip()] = resolved
    except OSError:
        pass
    return mapping


def cmd_places() -> dict[str, Any]:
    home = Path.home()
    xdg = parse_user_dirs(home)
    trash_dir = Path(os.environ.get("XDG_DATA_HOME", home / ".local/share")) / "Trash/files"

    def pick_dir(candidates: list[Path | None]) -> str:
        for cand in candidates:
            if cand is None:
                continue
            try:
                resolved = cand.resolve()
                if resolved == home.resolve():
                    continue
                if cand.exists() and cand.is_dir():
                    return str(cand)
            except OSError:
                continue
        return ""

    places: list[dict[str, str]] = [
        {"label": "Home", "icon": "home", "path": str(home), "shortcut": "gh"}
    ]

    optional_specs = [
        ("Desktop", "desktop_windows", "", [xdg.get("XDG_DESKTOP_DIR"), home / "Desktop", home / "바탕화면"]),
        ("Documents", "description", "gD", [xdg.get("XDG_DOCUMENTS_DIR"), home / "Documents", home / "Dokumente", home / "서류"]),
        ("Downloads", "download", "gd", [xdg.get("XDG_DOWNLOAD_DIR"), home / "Downloads", home / "다운로드"]),
        ("Music", "music_note", "gm", [xdg.get("XDG_MUSIC_DIR"), home / "Music", home / "음악"]),
        ("Pictures", "image", "gp", [xdg.get("XDG_PICTURES_DIR"), home / "Pictures", home / "Bilder", home / "사진"]),
        ("Videos", "movie", "gv", [xdg.get("XDG_VIDEOS_DIR"), home / "Videos", home / "동영상"]),
        ("Projects", "code", "gP", [xdg.get("XDG_PROJECTS_DIR"), home / "Projects", home / "프로젝트"]),
    ]

    seen_paths = {str(home)}
    for label, icon, shortcut, cands in optional_specs:
        found = pick_dir(cands)
        if found and found not in seen_paths:
            seen_paths.add(found)
            places.append({"label": label, "icon": icon, "path": found, "shortcut": shortcut})

    places.append({
        "label": "Trash",
        "icon": "delete",
        "path": str(trash_dir),
        "shortcut": "gt",
    })
    return {"places": places}


def get_dir_total_size(path: Path) -> str:
    try:
        resolved = path.resolve()
        res = subprocess.run(
            ["du", "-sb", str(resolved)],
            capture_output=True,
            text=True,
            timeout=0.75,
        )
        if res.returncode == 0 and res.stdout.strip():
            total_bytes = int(res.stdout.splitlines()[0].split()[0])
            return format_size(total_bytes)
    except subprocess.TimeoutExpired:
        try:
            shallow = sum(
                c.stat(follow_symlinks=False).st_size
                for c in path.iterdir()
                if c.is_file(follow_symlinks=False)
            )
            return f"> {format_size(shallow)}"
        except OSError:
            return "Large dir"
    except Exception:
        pass
    return "—"


def format_duration(seconds_val: Any) -> str:
    try:
        total = int(float(seconds_val))
    except (TypeError, ValueError):
        return ""
    if total < 0:
        return ""
    h, rem = divmod(total, 3600)
    m, s = divmod(rem, 60)
    if h > 0:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m}:{s:02d}"


def get_thumb_cache_path(path: Path, st: os.stat_result) -> Path:
    cache_root = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "quickshell/file_explorer_thumbs"
    cache_root.mkdir(parents=True, exist_ok=True)
    key = f"{path}:{st.st_mtime_ns}:{st.st_size}".encode("utf-8", errors="ignore")
    digest = hashlib.sha256(key).hexdigest()[:24]
    return cache_root / f"{digest}.png"


def inspect_pdf(path: Path, st: os.stat_result) -> dict[str, Any]:
    out: dict[str, Any] = {"previewImage": "", "pageCount": 0, "mediaMeta": "", "mediaTitle": ""}
    if shutil.which("pdfinfo"):
        try:
            res = subprocess.run(["pdfinfo", str(path)], capture_output=True, text=True, timeout=1.0)
            if res.returncode == 0:
                for line in res.stdout.splitlines():
                    if line.startswith("Pages:"):
                        out["pageCount"] = int(line.split(":", 1)[1].strip())
                    elif line.startswith("Page size:"):
                        out["mediaMeta"] = line.split(":", 1)[1].strip().split("(")[0].strip()
                    elif line.startswith("Title:"):
                        out["mediaTitle"] = line.split(":", 1)[1].strip()
        except Exception:
            pass
    thumb = get_thumb_cache_path(path, st)
    if not thumb.exists() and shutil.which("pdftoppm"):
        try:
            stem = str(thumb.with_suffix(""))
            subprocess.run(
                ["pdftoppm", "-png", "-f", "1", "-l", "1", "-scale-to", "960", "-singlefile", str(path), stem],
                capture_output=True,
                timeout=2.0,
            )
        except Exception:
            pass
    if thumb.exists():
        out["previewImage"] = str(thumb)
    return out


def inspect_av(path: Path, st: os.stat_result, is_video: bool) -> dict[str, Any]:
    out: dict[str, Any] = {
        "previewImage": "",
        "dimensions": "",
        "mediaDuration": "",
        "mediaMeta": "",
        "mediaTitle": "",
        "mediaArtist": "",
        "mediaAlbum": "",
    }
    if shutil.which("ffprobe"):
        try:
            res = subprocess.run(
                ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", str(path)],
                capture_output=True,
                text=True,
                timeout=1.2,
            )
            if res.returncode == 0 and res.stdout.strip():
                data = json.loads(res.stdout)
                fmt = data.get("format", {})
                tags = {k.lower(): v for k, v in (fmt.get("tags") or {}).items()}
                out["mediaDuration"] = format_duration(fmt.get("duration"))
                out["mediaTitle"] = str(tags.get("title", "")).strip()
                out["mediaArtist"] = str(tags.get("artist", "")).strip()
                out["mediaAlbum"] = str(tags.get("album", "")).strip()

                streams = data.get("streams", [])
                v_stream = next((s for s in streams if s.get("codec_type") == "video" and not s.get("disposition", {}).get("attached_pic")), None)
                a_stream = next((s for s in streams if s.get("codec_type") == "audio"), None)
                if is_video and v_stream:
                    w = v_stream.get("width")
                    h = v_stream.get("height")
                    codec = v_stream.get("codec_name", "")
                    if w and h:
                        out["dimensions"] = f"{w} x {h}"
                    parts = [p for p in [out["dimensions"], codec] if p]
                    out["mediaMeta"] = " • ".join(parts)
                elif a_stream:
                    codec = str(a_stream.get("codec_name", "")).upper()
                    br = fmt.get("bit_rate") or a_stream.get("bit_rate")
                    kbps = f"{int(int(br) / 1000)} kbps" if br and str(br).isdigit() else ""
                    out["mediaMeta"] = " • ".join([p for p in [codec, kbps] if p])
        except Exception:
            pass

    thumb = get_thumb_cache_path(path, st)
    if not thumb.exists():
        try:
            if is_video and shutil.which("ffmpegthumbnailer"):
                subprocess.run(
                    ["ffmpegthumbnailer", "-i", str(path), "-o", str(thumb), "-s", "720", "-q", "8"],
                    capture_output=True,
                    timeout=2.0,
                )
            elif shutil.which("ffmpeg"):
                subprocess.run(
                    ["ffmpeg", "-y", "-i", str(path), "-an", "-vcodec", "png", "-frames:v", "1", str(thumb)],
                    capture_output=True,
                    timeout=1.5,
                )
        except Exception:
            pass
    if thumb.exists() and thumb.stat().st_size > 0:
        out["previewImage"] = str(thumb)
    return out


def cmd_inspect(target: str) -> dict[str, Any]:
    path = Path(target)
    if not path.exists() and not path.is_symlink():
        return {"exists": False, "path": target, "name": path.name}

    is_symlink = path.is_symlink()
    broken_symlink = is_symlink and not path.exists()
    st = path.lstat() if broken_symlink else path.stat()
    is_dir = path.is_dir()
    ext = path.suffix.lower()

    mime, _ = mimetypes.guess_type(str(path))
    if is_dir:
        mime = "inode/directory"
    elif not mime:
        mime = "application/octet-stream"

    created_ts = getattr(st, "st_birthtime", None) or st.st_ctime
    perms = oct(st.st_mode & 0o777)[2:].zfill(3)

    category = "binary"
    if is_dir:
        category = "dir"
    elif ext in IMAGE_EXTENSIONS:
        category = "image"
    elif any(path.name.lower().endswith(s) for s in (".tar.gz", ".tar.bz2", ".tar.xz")) or ext in ARCHIVE_EXTENSIONS:
        category = "archive"
    elif ext in AUDIO_EXTENSIONS:
        category = "audio"
    elif ext in VIDEO_EXTENSIONS:
        category = "video"
    elif ext in PDF_EXTENSIONS:
        category = "pdf"
    elif is_probably_text(path):
        category = "text"

    result: dict[str, Any] = {
        "exists": True,
        "path": str(path),
        "name": path.name or str(path),
        "isDir": is_dir,
        "isSymlink": is_symlink,
        "symlinkTarget": os.readlink(path) if is_symlink else "",
        "category": category,
        "ext": ext.lstrip(".").upper(),
        "mime": mime,
        "size": st.st_size,
        "sizeHuman": "—" if is_dir else format_size(st.st_size),
        "modified": format_timestamp(st.st_mtime),
        "created": format_timestamp(created_ts),
        "permissions": perms,
        "dimensions": "",
        "previewImage": "",
        "pageCount": 0,
        "mediaDuration": "",
        "mediaMeta": "",
        "mediaTitle": "",
        "mediaArtist": "",
        "mediaAlbum": "",
        "lineCount": 0,
        "textPreview": "",
        "textPreviewHtml": "",
        "textHtmlLines": [],
        "textTruncated": False,
        "dirItems": [],
        "dirCount": 0,
        "dirSizeHuman": "",
        "archiveEntries": [],
        "isEditableText": category == "text",
    }

    if category == "image":
        result["dimensions"] = get_image_dimensions(path)
    elif category == "text":
        preview, lines, truncated = read_text_preview(path)
        html_lines, snippet_html = highlight_code_lines(path.name, preview)
        result["textPreview"] = preview
        result["textPreviewHtml"] = snippet_html
        result["textHtmlLines"] = html_lines
        result["lineCount"] = lines
        result["textTruncated"] = truncated
    elif category == "archive":
        result["archiveEntries"] = read_archive_entries(path)
    elif category == "pdf":
        result.update(inspect_pdf(path, st))
    elif category in ("video", "audio"):
        result.update(inspect_av(path, st, category == "video"))
    elif category == "dir":
        result["dirSizeHuman"] = get_dir_total_size(path)
        result["sizeHuman"] = result["dirSizeHuman"]
        try:
            children = sorted(
                path.iterdir(),
                key=lambda p: (not p.is_dir(), p.name.lower()),
            )
            result["dirCount"] = len(children)
            result["dirItems"] = [
                {"name": c.name, "isDir": c.is_dir()}
                for c in children[:80]
            ]
        except OSError:
            pass

    return result


def score_fuzzy_match(query_tokens: list[str], name: str, rel_path: str) -> int:
    if not query_tokens:
        return rel_path.count("/") * 10 + len(name)
    name_l = name.lower()
    rel_l = rel_path.lower()
    score = 0
    for tok in query_tokens:
        if name_l == tok:
            score -= 200
        elif name_l.startswith(tok):
            score -= 120
        elif tok in name_l:
            score -= 70
        elif tok in rel_l:
            score -= 30
        else:
            # Subsequence penalty
            idx = 0
            for ch in tok:
                found = rel_l.find(ch, idx)
                if found < 0:
                    return 999999
                score += (found - idx)
                idx = found + 1
    return score + rel_path.count("/") * 4 + len(rel_path)


def cmd_find(root_dir: str, query: str, include_hidden: bool = False, limit: int = 60) -> dict[str, Any]:
    root_path = Path(root_dir)
    if not root_path.exists() or not root_path.is_dir():
        return {"results": [], "error": "Directory not found"}

    tokens = [t.lower() for t in query.strip().split() if t]
    entries: list[tuple[int, dict[str, Any]]] = []

    if shutil.which("fd"):
        cmd = ["fd", "--color", "never", "--max-results", "350", "-E", ".git"]
        if include_hidden:
            cmd.append("--hidden")
        if tokens:
            # Build broad full-path regex on first token to let fd filter at native speed
            pattern = ".*".join(re.escape(ch) for ch in tokens[0])
            cmd.extend(["-i", "-p", pattern, "."])
        else:
            cmd.extend(["--max-depth", "3", "."])

        try:
            res = subprocess.run(
                cmd,
                cwd=str(root_path),
                capture_output=True,
                text=True,
                timeout=1.5,
            )
            for raw in res.stdout.splitlines():
                rel = raw.rstrip("/")
                if rel.startswith("./"):
                    rel = rel[2:]
                if not rel or rel == ".":
                    continue
                full = root_path / rel
                is_dir = raw.endswith("/") or full.is_dir()
                name = full.name or rel
                s = score_fuzzy_match(tokens, name, rel)
                if s >= 999999:
                    continue
                entries.append((s, {
                    "name": name,
                    "relPath": rel,
                    "path": str(full),
                    "isDir": is_dir,
                }))
        except Exception:
            pass
    else:
        skip_dirs = {".git", "node_modules", "__pycache__", ".cache"}
        pattern = ".*".join(re.escape(ch) for ch in tokens[0]) if tokens else ""
        rx = re.compile(pattern, re.IGNORECASE) if pattern else None
        count = 0
        for dirpath, dirnames, filenames in os.walk(root_path):
            dirnames[:] = [
                d for d in dirnames
                if d not in skip_dirs and (include_hidden or not d.startswith("."))
            ]
            rel_base = os.path.relpath(dirpath, root_path)
            for d in dirnames:
                rel = d if rel_base == "." else f"{rel_base}/{d}"
                if rx and not rx.search(rel):
                    continue
                s = score_fuzzy_match(tokens, d, rel)
                if s < 999999:
                    entries.append((s, {"name": d, "relPath": rel, "path": str(Path(dirpath) / d), "isDir": True}))
                    count += 1
            for f in filenames:
                if not include_hidden and f.startswith("."):
                    continue
                rel = f if rel_base == "." else f"{rel_base}/{f}"
                if rx and not rx.search(rel):
                    continue
                s = score_fuzzy_match(tokens, f, rel)
                if s < 999999:
                    entries.append((s, {"name": f, "relPath": rel, "path": str(Path(dirpath) / f), "isDir": False}))
                    count += 1
            if count >= 350:
                break

    entries.sort(key=lambda pair: (pair[0], pair[1]["relPath"].lower()))
    return {
        "results": [item for _, item in entries[:limit]],
        "totalMatched": len(entries),
    }


def cmd_complete(current_dir: str, partial: str, dirs_only: bool = False, include_hidden: bool = False, limit: int = 24) -> dict[str, Any]:
    raw = partial or ""
    home = Path.home()

    # Split into parent prefix (preserving user's ~/ or relative style) + leaf prefix
    if "/" in raw:
        idx = raw.rfind("/")
        typed_dir = raw[: idx + 1]
        leaf = raw[idx + 1 :]
        if typed_dir.startswith("~/"):
            search_dir = home / typed_dir[2:]
        elif typed_dir == "/":
            search_dir = Path("/")
        elif typed_dir.startswith("/"):
            search_dir = Path(typed_dir)
        else:
            search_dir = Path(current_dir) / typed_dir
    else:
        if raw == "~":
            return {"common": "~/", "matches": [{"display": "~/", "completed": "~/"}]}
        typed_dir = ""
        leaf = raw
        search_dir = Path(current_dir)

    if not search_dir.exists() or not search_dir.is_dir():
        return {"common": raw, "matches": []}

    leaf_lower = leaf.lower()
    show_dot = include_hidden or leaf.startswith(".")
    raw_matches: list[tuple[bool, str]] = []
    try:
        for entry in search_dir.iterdir():
            name = entry.name
            if not show_dot and name.startswith("."):
                continue
            is_dir = entry.is_dir()
            if dirs_only and not is_dir:
                continue
            if leaf_lower and not name.lower().startswith(leaf_lower):
                continue
            raw_matches.append((is_dir, name))
    except OSError:
        return {"common": raw, "matches": []}

    raw_matches.sort(key=lambda pair: (not pair[0], pair[1].lower()))
    matches = []
    for is_dir, name in raw_matches[:limit]:
        suffix = "/" if is_dir else ""
        matches.append({
            "display": name + suffix,
            "completed": typed_dir + name + suffix,
            "isDir": is_dir,
        })

    common = raw
    if matches:
        # Longest common case-preserving prefix of completed strings
        first = matches[0]["completed"]
        prefix_len = len(first)
        for m in matches[1:]:
            s = m["completed"]
            prefix_len = min(prefix_len, len(s))
            for i in range(prefix_len):
                if first[i].lower() != s[i].lower():
                    prefix_len = i
                    break
        if prefix_len >= len(raw):
            common = first[:prefix_len]

    return {"common": common, "matches": matches}


def cmd_git(directory: str) -> dict[str, Any]:
    target = Path(directory)
    if not target.exists() or not target.is_dir() or not shutil.which("git"):
        return {"inRepo": False, "branch": "", "dirtyCount": 0, "statuses": {}}
    try:
        top_res = subprocess.run(
            ["git", "-C", str(target), "rev-parse", "--show-toplevel", "--abbrev-ref", "HEAD"],
            capture_output=True,
            text=True,
            timeout=0.6,
        )
        if top_res.returncode != 0:
            return {"inRepo": False, "branch": "", "dirtyCount": 0, "statuses": {}}
        lines = top_res.stdout.splitlines()
        if len(lines) < 2:
            return {"inRepo": False, "branch": "", "dirtyCount": 0, "statuses": {}}
        toplevel = Path(lines[0].strip()).resolve()
        branch = lines[1].strip()
        cur_resolved = target.resolve()

        st_res = subprocess.run(
            ["git", "-C", str(toplevel), "status", "--porcelain=v1", "-z", "-uall"],
            capture_output=True,
            timeout=0.8,
        )
        statuses: dict[str, str] = {}
        dirty_count = 0
        if st_res.returncode == 0 and st_res.stdout:
            tokens = st_res.stdout.decode("utf-8", errors="replace").split("\0")
            idx = 0
            priority = {"D": 1, "R": 2, "?": 3, "A": 4, "M": 5}
            while idx < len(tokens):
                entry = tokens[idx]
                idx += 1
                if len(entry) < 4:
                    continue
                xy = entry[:2]
                rel_from_top = entry[3:]
                if xy[0] in ("R", "C") and idx < len(tokens):
                    # Next NUL token is old path in -z porcelain; rel_from_top is new path
                    idx += 1
                dirty_count += 1
                if xy == "??":
                    code = "?"
                elif "M" in xy:
                    code = "M"
                elif "A" in xy:
                    code = "A"
                elif "R" in xy:
                    code = "R"
                elif "D" in xy:
                    code = "D"
                else:
                    code = "M"

                full_changed = (toplevel / rel_from_top).resolve() if not rel_from_top.startswith("/") else Path(rel_from_top)
                try:
                    rel_to_cur = full_changed.relative_to(cur_resolved)
                except ValueError:
                    continue
                if not rel_to_cur.parts:
                    continue
                top_name = rel_to_cur.parts[0]
                prev = statuses.get(top_name, "")
                if priority.get(code, 0) > priority.get(prev, 0):
                    statuses[top_name] = code

        return {
            "inRepo": True,
            "branch": branch,
            "dirtyCount": dirty_count,
            "statuses": statuses,
        }
    except Exception:
        return {"inRepo": False, "branch": "", "dirtyCount": 0, "statuses": {}}


def cmd_devices() -> dict[str, Any]:
    devices: list[dict[str, Any]] = []
    seen_sources: set[str] = set()
    try:
        res = subprocess.run(
            ["df", "-B1", "--output=source,size,used,avail,pcent,target"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if res.returncode == 0:
            for line in res.stdout.splitlines()[1:]:
                parts = line.split()
                if len(parts) < 6:
                    continue
                src, size_s, used_s, avail_s, pct_s, target = parts[0], parts[1], parts[2], parts[3], parts[4], " ".join(parts[5:])
                if not src.startswith("/dev/"):
                    continue
                if target.startswith(("/boot", "/efi")):
                    continue
                if src in seen_sources:
                    continue
                seen_sources.add(src)
                size = int(size_s)
                used = int(used_s)
                avail = int(avail_s)
                label = "/" if target == "/" else (Path(target).name.capitalize() or target)
                devices.append({
                    "label": label,
                    "mount": target,
                    "freeHuman": f"{int(avail / (1024 ** 3))} GB free" if avail >= 1024 ** 3 else f"{format_size(avail)} free",
                    "usedFraction": round(used / size, 3) if size > 0 else 0.0,
                    "percentText": pct_s,
                })
    except Exception:
        pass

    # Live block I/O sectors (read + write across physical/nvme/sd/vd/dm devices)
    io_sectors = 0
    try:
        with open("/proc/diskstats", "r", encoding="utf-8") as f:
            for line in f:
                cols = line.split()
                if len(cols) < 10:
                    continue
                dev = cols[2]
                if dev.startswith(("loop", "ram", "zram")):
                    continue
                # Skip partition sub-entries when whole disk is present (e.g. nvme0n1p1, sda1)
                if (dev.startswith("nvme") and "p" in dev.split("n")[-1]) or (
                    dev.startswith(("sd", "vd", "hd")) and dev[-1].isdigit()
                ):
                    continue
                sectors_read = int(cols[5])
                sectors_written = int(cols[9])
                io_sectors += sectors_read + sectors_written
    except OSError:
        pass

    return {
        "devices": devices[:4],
        "ioSectors": io_sectors,
    }


def unique_dest(dest: Path) -> Path:
    if not dest.exists() and not dest.is_symlink():
        return dest
    stem = dest.stem
    suffix = dest.suffix
    parent = dest.parent
    idx = 1
    while True:
        candidate = parent / f"{stem}_copy{idx if idx > 1 else ''}{suffix}"
        if not candidate.exists() and not candidate.is_symlink():
            return candidate
        idx += 1


def parse_trashinfo(info_path: Path) -> tuple[str, str]:
    orig_path = ""
    del_date = ""
    try:
        for line in info_path.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("Path="):
                raw_p = unquote(line[5:].strip())
                if not raw_p.startswith("/"):
                    # Relative paths in mount-local .Trash-uid are relative to mount root
                    mount_root = info_path.parent.parent.parent
                    raw_p = str(mount_root / raw_p)
                orig_path = raw_p
            elif line.startswith("DeletionDate="):
                del_date = line[13:].strip()
    except OSError:
        pass
    return orig_path, del_date


def restore_from_trash(targets: list[Path]) -> tuple[int, list[str]]:
    data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    default_trash = data_home / "Trash"
    uid = os.getuid()
    restored = 0
    restored_paths: list[str] = []

    for item in targets:
        # Case A: user selected an entry directly inside .../Trash/files/<name>
        if item.parent.name == "files" and (item.parent.parent / "info" / f"{item.name}.trashinfo").exists():
            trash_file = item
            info_file = item.parent.parent / "info" / f"{item.name}.trashinfo"
            orig_str, _ = parse_trashinfo(info_file)
            if not orig_str:
                continue
        else:
            # Case B: undo stack provided original path; search default + mount trash info dirs
            cand_trash_dirs = [default_trash]
            cur = item.parent
            while cur != cur.parent:
                cand_mount_trash = cur / f".Trash-{uid}"
                if cand_mount_trash.is_dir() and cand_mount_trash not in cand_trash_dirs:
                    cand_trash_dirs.append(cand_mount_trash)
                cur = cur.parent

            best: tuple[str, Path, Path, str] | None = None
            target_str = str(item)
            for tdir in cand_trash_dirs:
                info_dir = tdir / "info"
                files_dir = tdir / "files"
                if not info_dir.is_dir():
                    continue
                for info_p in info_dir.glob("*.trashinfo"):
                    orig_str, del_date = parse_trashinfo(info_p)
                    if orig_str == target_str:
                        t_file = files_dir / info_p.stem
                        if t_file.exists() or t_file.is_symlink():
                            if best is None or del_date > best[0]:
                                best = (del_date, t_file, info_p, orig_str)
            if best is None:
                continue
            _, trash_file, info_file, orig_str = best

        dest = Path(orig_str)
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists() or dest.is_symlink():
            dest = unique_dest(dest)
        shutil.move(str(trash_file), str(dest))
        info_file.unlink(missing_ok=True)
        restored += 1
        restored_paths.append(str(dest))

    return restored, restored_paths


def apply_chmod_spec(current_mode: int, is_dir: bool, spec: str) -> int:
    clean = spec.strip()
    if not clean:
        raise ValueError("Missing mode specification")
    if re.fullmatch(r"0?[0-7]{3,4}", clean):
        return int(clean, 8)

    umask_val = os.umask(0)
    os.umask(umask_val)
    new_mode = current_mode & 0o7777
    who_bits_map = {"u": 0o700, "g": 0o070, "o": 0o007, "a": 0o777}
    for raw_clause in clean.split(","):
        clause = raw_clause.strip()
        match = re.fullmatch(r"([ugoa]*)([+\-=])([rwxX]+)", clause)
        if not match:
            raise ValueError(f"Invalid chmod mode: {spec}")
        who_str, op_ch, perms_str = match.group(1), match.group(2), match.group(3)
        if not who_str:
            who_mask = 0o777 & (~umask_val)
        else:
            who_mask = 0
            for ch in who_str:
                who_mask |= who_bits_map[ch]

        perm_bits = 0
        for ch in perms_str:
            if ch == "r":
                perm_bits |= 0o444
            elif ch == "w":
                perm_bits |= 0o222
            elif ch == "x":
                perm_bits |= 0o111
            elif ch == "X" and (is_dir or (current_mode & 0o111)):
                perm_bits |= 0o111

        apply_bits = perm_bits & who_mask
        if op_ch == "+":
            new_mode |= apply_bits
        elif op_ch == "-":
            new_mode &= ~apply_bits
        else:
            new_mode = (new_mode & ~(who_mask & 0o777)) | apply_bits
    return new_mode


def cmd_ops(payload_json: str) -> dict[str, Any]:
    req = json.loads(payload_json)
    op = req.get("op", "")
    try:
        if op == "copy":
            dest_dir = Path(req["destDir"])
            sources = [Path(s) for s in req.get("sources", [])]
            created: list[str] = []
            for src in sources:
                if not src.exists():
                    continue
                target = unique_dest(dest_dir / src.name)
                if src.is_dir():
                    shutil.copytree(src, target, symlinks=True)
                else:
                    shutil.copy2(src, target)
                created.append(str(target))
            return {
                "ok": True,
                "message": f"Copied {len(created)} item(s)",
                "newPath": created[-1] if created else "",
                "undo": {"op": "delete", "paths": created, "label": f"copy ({len(created)})"} if created else None,
            }

        if op == "move":
            dest_dir = Path(req["destDir"])
            sources = [Path(s) for s in req.get("sources", [])]
            moved_pairs: list[dict[str, str]] = []
            for src in sources:
                if not src.exists():
                    continue
                target = dest_dir / src.name
                if target == src:
                    continue
                if target.exists():
                    target = unique_dest(target)
                shutil.move(str(src), str(target))
                moved_pairs.append({"from": str(target), "to": str(src)})
            return {
                "ok": True,
                "message": f"Moved {len(moved_pairs)} item(s)",
                "newPath": moved_pairs[-1]["from"] if moved_pairs else "",
                "undo": {"op": "move_pairs", "pairs": moved_pairs, "label": f"move ({len(moved_pairs)})"} if moved_pairs else None,
            }

        if op == "move_pairs":
            pairs = req.get("pairs", [])
            restored = 0
            last_dest = ""
            for pair in pairs:
                src = Path(pair["from"])
                dest = Path(pair["to"])
                if not src.exists() and not src.is_symlink():
                    continue
                dest.parent.mkdir(parents=True, exist_ok=True)
                if dest.exists() or dest.is_symlink():
                    dest = unique_dest(dest)
                shutil.move(str(src), str(dest))
                restored += 1
                last_dest = str(dest)
            return {"ok": True, "message": f"Restored {restored} moved item(s)", "newPath": last_dest}

        if op == "rename":
            src = Path(req["path"])
            new_name = req["newName"].strip()
            if not new_name or "/" in new_name:
                return {"ok": False, "message": "Invalid name"}
            target = src.parent / new_name
            if target.exists():
                return {"ok": False, "message": f"'{new_name}' already exists"}
            old_name = src.name
            src.rename(target)
            return {
                "ok": True,
                "message": f"Renamed to {new_name}",
                "newPath": str(target),
                "undo": {"op": "rename", "path": str(target), "newName": old_name, "label": f"rename '{old_name}'"},
            }

        if op == "mkdir":
            target = Path(req["path"])
            target.mkdir(parents=True, exist_ok=False)
            return {
                "ok": True,
                "message": f"Created folder {target.name}",
                "newPath": str(target),
                "undo": {"op": "delete", "paths": [str(target)], "label": f"mkdir '{target.name}'"},
            }

        if op == "touch":
            target = Path(req["path"])
            already_exists = target.exists() or target.is_symlink()
            target.parent.mkdir(parents=True, exist_ok=True)
            target.touch(exist_ok=True)
            return {
                "ok": True,
                "message": f"Created file {target.name}",
                "newPath": str(target),
                "undo": None if already_exists else {"op": "delete", "paths": [str(target)], "label": f"touch '{target.name}'"},
            }

        if op == "trash":
            paths = [str(Path(p)) for p in req.get("paths", [])]
            if not paths:
                return {"ok": False, "message": "Nothing selected"}
            trash_cmd = "gio" if shutil.which("gio") else ("trash-put" if shutil.which("trash-put") else "")
            if not trash_cmd:
                return {"ok": False, "message": "No trash tool (gio/trash-put) found"}
            cmd_args = ["gio", "trash", *paths] if trash_cmd == "gio" else ["trash-put", *paths]
            res = subprocess.run(cmd_args, capture_output=True, text=True)
            if res.returncode == 0:
                return {
                    "ok": True,
                    "message": f"Moved {len(paths)} item(s) to Trash",
                    "undo": {"op": "restore", "paths": paths, "label": f"trash ({len(paths)})"},
                }
            return {"ok": False, "message": res.stderr.strip() or "Trash failed"}

        if op == "restore":
            targets = [Path(p) for p in req.get("paths", [])]
            if not targets:
                return {"ok": False, "message": "Nothing selected to restore"}
            count, restored_paths = restore_from_trash(targets)
            if count == 0:
                return {"ok": False, "message": "No matching Trash metadata found"}
            return {
                "ok": True,
                "message": f"Restored {count} item(s) from Trash",
                "newPath": restored_paths[-1] if restored_paths else "",
            }

        if op == "extract":
            src = Path(req["path"])
            if not src.exists() or not src.is_file():
                return {"ok": False, "message": "Archive file not found"}
            name_lower = src.name.lower()
            stem = src.name
            for multi_ext in (".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst"):
                if name_lower.endswith(multi_ext):
                    stem = src.name[: -len(multi_ext)]
                    break
            else:
                stem = src.stem
            dest_parent = Path(req.get("destDir") or src.parent)
            target_dir = unique_dest(dest_parent / (stem or "extracted"))
            target_dir.mkdir(parents=True, exist_ok=False)
            target_resolved = target_dir.resolve()

            if name_lower.endswith(".zip"):
                with zipfile.ZipFile(src, "r") as zf:
                    for info in zf.infolist():
                        dest_member = (target_dir / info.filename).resolve()
                        if dest_member != target_resolved and target_resolved not in dest_member.parents:
                            raise ValueError(f"Unsafe archive path: {info.filename}")
                    zf.extractall(target_dir)
            elif any(name_lower.endswith(s) for s in (".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tar.xz")):
                with tarfile.open(src, "r:*") as tf:
                    for member in tf.getmembers():
                        dest_member = (target_dir / member.name).resolve()
                        if dest_member != target_resolved and target_resolved not in dest_member.parents:
                            raise ValueError(f"Unsafe archive path: {member.name}")
                    try:
                        tf.extractall(target_dir, filter="data")
                    except TypeError:
                        tf.extractall(target_dir)
            elif shutil.which("7z"):
                res = subprocess.run(["7z", "x", "-y", f"-o{target_dir}", str(src)], capture_output=True, text=True)
                if res.returncode != 0:
                    shutil.rmtree(target_dir, ignore_errors=True)
                    return {"ok": False, "message": res.stderr.strip() or "Extraction failed"}
            else:
                shutil.rmtree(target_dir, ignore_errors=True)
                return {"ok": False, "message": "Unsupported archive format"}

            return {
                "ok": True,
                "message": f"Extracted to {target_dir.name}/",
                "newPath": str(target_dir),
                "undo": {"op": "delete", "paths": [str(target_dir)], "label": f"extract '{target_dir.name}'"},
            }

        if op == "zip":
            dest_dir = Path(req["destDir"])
            sources = [Path(s) for s in req.get("sources", []) if Path(s).exists()]
            if not sources:
                return {"ok": False, "message": "Nothing selected to compress"}
            raw_name = (req.get("name") or "").strip()
            if not raw_name:
                base = sources[0].stem if len(sources) == 1 else "archive"
                raw_name = f"{base}.zip"
            if "/" in raw_name:
                return {"ok": False, "message": "Invalid archive name"}
            lower_n = raw_name.lower()
            if not lower_n.endswith((".zip", ".tar.gz", ".tgz")):
                raw_name += ".zip"
                lower_n = raw_name.lower()

            out_path = unique_dest(dest_dir / raw_name)
            if lower_n.endswith((".tar.gz", ".tgz")):
                with tarfile.open(out_path, "w:gz") as tf:
                    for src in sources:
                        tf.add(src, arcname=src.name)
            else:
                with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                    for src in sources:
                        if src.is_dir():
                            base_parent = src.parent
                            for item in src.rglob("*"):
                                zf.write(item, arcname=str(item.relative_to(base_parent)))
                        else:
                            zf.write(src, arcname=src.name)

            return {
                "ok": True,
                "message": f"Created {out_path.name}",
                "newPath": str(out_path),
                "undo": {"op": "delete", "paths": [str(out_path)], "label": f"compress '{out_path.name}'"},
            }

        if op == "chmod":
            mode_spec = str(req.get("mode") or "").strip()
            paths = [Path(p) for p in req.get("paths", []) if Path(p).exists()]
            if not paths:
                return {"ok": False, "message": "No existing target paths"}
            if not mode_spec:
                return {"ok": False, "message": "Usage: :chmod <+x|-x|755>"}
            undo_items = []
            for p in paths:
                cur_mode = stat.S_IMODE(p.stat().st_mode)
                target_mode = apply_chmod_spec(cur_mode, p.is_dir(), mode_spec)
                os.chmod(p, target_mode)
                undo_items.append({"path": str(p), "mode": cur_mode})
            label_target = paths[0].name if len(paths) == 1 else f"{len(paths)} item(s)"
            return {
                "ok": True,
                "message": f"chmod {mode_spec} -> {label_target}",
                "newPath": str(paths[0]),
                "undo": {"op": "chmod_restore", "items": undo_items, "label": f"chmod {mode_spec}"},
            }

        if op == "chmod_restore":
            items = req.get("items", [])
            restored = 0
            for item in items:
                p = Path(item.get("path", ""))
                if p.exists() and "mode" in item:
                    os.chmod(p, int(item["mode"]))
                    restored += 1
            return {"ok": True, "message": f"Restored permissions on {restored} item(s)"}

        if op == "delete":
            paths = [Path(p) for p in req.get("paths", [])]
            deleted = 0
            for p in paths:
                if p.is_symlink() or p.is_file():
                    p.unlink(missing_ok=True)
                    deleted += 1
                elif p.is_dir():
                    shutil.rmtree(p)
                    deleted += 1
            return {"ok": True, "message": f"Permanently deleted {deleted} item(s)"}

        return {"ok": False, "message": f"Unknown op: {op}"}
    except Exception as exc:
        return {"ok": False, "message": str(exc)}


def _image_to_png_bytes(path: Path) -> tuple[bytes, str]:
    """Return (bytes, mime_type) for an image file, normalizing raster/SVG to PNG for wide app compatibility."""
    ext = path.suffix.lower()
    if ext == ".png":
        return path.read_bytes(), "image/png"

    if ext == ".svg":
        for tool_cmd in (
            ["rsvg-convert", "-f", "png", str(path)],
            ["magick", str(path), "png:-"],
        ):
            if shutil.which(tool_cmd[0]):
                res = subprocess.run(tool_cmd, capture_output=True, timeout=8)
                if res.returncode == 0 and res.stdout:
                    return res.stdout, "image/png"
        return path.read_bytes(), "image/svg+xml"

    try:
        from PIL import Image

        with Image.open(path) as img:
            buf = io.BytesIO()
            if img.mode not in ("RGB", "RGBA"):
                img = img.convert("RGBA" if "A" in img.getbands() else "RGB")
            img.save(buf, format="PNG")
            data = buf.getvalue()
            if data:
                return data, "image/png"
    except Exception:
        pass

    if shutil.which("magick"):
        res = subprocess.run(["magick", str(path) + "[0]", "png:-"], capture_output=True, timeout=8)
        if res.returncode == 0 and res.stdout:
            return res.stdout, "image/png"

    mime, _ = mimetypes.guess_type(str(path))
    return path.read_bytes(), (mime or "application/octet-stream")


def _wl_copy_bytes(data: bytes, mime_type: str) -> bool:
    if not shutil.which("wl-copy"):
        return False
    proc = subprocess.Popen(
        ["wl-copy", "--type", mime_type],
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    proc.communicate(input=data, timeout=4)
    return proc.returncode == 0


def cmd_copy_clipboard(payload_json: str) -> dict[str, Any]:
    try:
        req = json.loads(payload_json)
        raw_paths = req.get("paths", [])
    except Exception as exc:
        return {"ok": False, "message": str(exc)}

    valid_paths: list[Path] = []
    for raw in raw_paths:
        p = Path(str(raw))
        if p.exists():
            valid_paths.append(p)

    if not valid_paths:
        return {"ok": False, "message": "Nothing to copy"}

    if len(valid_paths) == 1 and valid_paths[0].is_file():
        target = valid_paths[0]
        ext = target.suffix.lower()
        guessed_mime, _ = mimetypes.guess_type(str(target))
        is_image = ext in IMAGE_EXTENSIONS or ext in {".tif", ".tiff", ".jxl", ".heic"} or bool(
            guessed_mime and guessed_mime.startswith("image/")
        )
        if is_image:
            try:
                data, mime_type = _image_to_png_bytes(target)
                if _wl_copy_bytes(data, mime_type):
                    return {
                        "ok": True,
                        "kind": "image",
                        "count": 1,
                        "message": f"Copied image {target.name} to clipboard",
                    }
            except Exception as exc:
                return {"ok": False, "message": f"Image copy failed: {exc}"}

    uri_lines = [Path(os.path.abspath(str(p))).as_uri() for p in valid_paths]
    uri_payload = ("\r\n".join(uri_lines) + "\r\n").encode("utf-8")
    if _wl_copy_bytes(uri_payload, "text/uri-list"):
        label = valid_paths[0].name if len(valid_paths) == 1 else f"{len(valid_paths)} items"
        return {
            "ok": True,
            "kind": "uri",
            "count": len(valid_paths),
            "message": f"Copied {label} to clipboard",
        }
    return {"ok": False, "message": "wl-copy unavailable or failed"}


def main() -> int:
    if len(sys.argv) < 2:
        print(json.dumps({"error": "missing command"}))
        return 1
    cmd = sys.argv[1]
    if cmd == "inspect" and len(sys.argv) >= 3:
        print(json.dumps(cmd_inspect(sys.argv[2])))
        return 0
    if cmd == "places":
        print(json.dumps(cmd_places()))
        return 0
    if cmd == "devices":
        print(json.dumps(cmd_devices()))
        return 0
    if cmd == "git" and len(sys.argv) >= 3:
        print(json.dumps(cmd_git(sys.argv[2])))
        return 0
    if cmd == "complete" and len(sys.argv) >= 3:
        cur_dir = sys.argv[2]
        partial = sys.argv[3] if len(sys.argv) >= 4 else ""
        dirs_only = (sys.argv[4] == "1") if len(sys.argv) >= 5 else False
        include_hidden = (sys.argv[5] == "1") if len(sys.argv) >= 6 else False
        print(json.dumps(cmd_complete(cur_dir, partial, dirs_only, include_hidden)))
        return 0
    if cmd == "find" and len(sys.argv) >= 3:
        root_dir = sys.argv[2]
        query = sys.argv[3] if len(sys.argv) >= 4 else ""
        include_hidden = (sys.argv[4] == "1") if len(sys.argv) >= 5 else False
        print(json.dumps(cmd_find(root_dir, query, include_hidden)))
        return 0
    if cmd == "op" and len(sys.argv) >= 3:
        print(json.dumps(cmd_ops(sys.argv[2])))
        return 0
    if cmd == "clipboard" and len(sys.argv) >= 3:
        print(json.dumps(cmd_copy_clipboard(sys.argv[2])))
        return 0
    print(json.dumps({"error": "invalid arguments"}))
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
