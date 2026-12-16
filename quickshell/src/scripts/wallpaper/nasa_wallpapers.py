#!/usr/bin/env python3
"""Find and download verified 8K+ images from the official ESA/Webb archive."""

import argparse
import concurrent.futures
import html
from html.parser import HTMLParser
import json
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


ARCHIVE = "https://esawebb.org"
USER_AGENT = "QuickshellWallpaperPicker/1.0"
MIN_EDGE = 7680
MAX_DOWNLOAD_BYTES = 2 * 1024 * 1024 * 1024


class PageParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.links = []
        self.meta = {}
        self.text = []
        self._link = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "a" and attrs.get("href"):
            self._link = {"href": attrs["href"], "text": []}
        elif tag == "meta":
            key = attrs.get("property") or attrs.get("name")
            if key and attrs.get("content"):
                self.meta[key.lower()] = attrs["content"]

    def handle_data(self, data):
        if data.strip():
            self.text.append(data.strip())
        if self._link is not None:
            self._link["text"].append(data.strip())

    def handle_endtag(self, tag):
        if tag == "a" and self._link is not None:
            self._link["text"] = " ".join(self._link["text"])
            self.links.append(self._link)
            self._link = None


def fetch(url, limit=4 * 1024 * 1024):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=25) as response:
        content_type = response.headers.get_content_type()
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Archive page exceeded the response limit")
    return data, content_type


def safe_archive_url(url):
    parsed = urllib.parse.urlparse(url)
    return parsed.scheme == "https" and parsed.hostname in {"esawebb.org", "www.esawebb.org", "cdn.esawebb.org"}


def absolute_url(url):
    return urllib.parse.urljoin(f"{ARCHIVE}/", html.unescape(url))


def parse_page(url):
    data, content_type = fetch(url)
    if "html" not in content_type:
        raise ValueError("ESA/Webb returned a non-HTML archive page")
    parser = PageParser()
    parser.feed(data.decode("utf-8", "replace"))
    return parser


def listing_pages(page):
    url = f"{ARCHIVE}/images/" if page == 1 else f"{ARCHIVE}/images/?page={page}"
    listing = parse_page(url)
    image_urls = []
    for link in listing.links:
        candidate = absolute_url(link["href"])
        parsed = urllib.parse.urlparse(candidate)
        if re.fullmatch(r"/images/[\w-]+/?", parsed.path) and candidate not in image_urls:
            image_urls.append(candidate)
    total = re.search(r"Showing\s+\d+\s+to\s+\d+\s+of\s+(\d+)", " ".join(listing.text), re.I)
    total_pages = (int(total.group(1)) + 49) // 50 if total else page
    return image_urls, page < total_pages


def inspect_image(url):
    try:
        page = parse_page(url)
    except (OSError, ValueError, urllib.error.URLError):
        return None
    content = " ".join(page.text)
    dimensions = re.search(r"Size:\s*(?:\|\s*)?(\d{3,6})\s*[x×]\s*(\d{3,6})\s*px", content, re.I)
    if not dimensions:
        return None
    width, height = map(int, dimensions.groups())
    if max(width, height) < MIN_EDGE:
        return None
    original = next((absolute_url(link["href"]) for link in page.links if "fullsize original" in link["text"].lower()), None)
    preview = next((absolute_url(link["href"]) for link in page.links if "screensize jpeg" in link["text"].lower()), None)
    preview = preview or next((absolute_url(link["href"]) for link in page.links if "large jpeg" in link["text"].lower()), page.meta.get("og:image", ""))
    if not original or not safe_archive_url(original) or not safe_archive_url(preview):
        return None
    image_id = urllib.parse.urlparse(url).path.strip("/").split("/")[-1]
    title = page.meta.get("og:title", image_id).split("|")[0].strip()
    description = page.meta.get("og:description", "")
    return {
        "id": image_id,
        "source": "webb",
        "title": title[:180],
        "description": description[:600],
        "date": "",
        "width": width,
        "height": height,
        "thumbnail": preview,
        "downloadUrl": original,
        "archiveUrl": url,
    }


def search(query, page_number):
    urls, has_more = listing_pages(page_number)
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as executor:
        images = [image for image in executor.map(inspect_image, urls) if image]
    needle = query.casefold().strip()
    if needle:
        images = [image for image in images if needle in f"{image['title']} {image['description']}".casefold()]
    return {"images": images, "hasMore": has_more}


def image_dimensions(path):
    identify = shutil.which("magick")
    if not identify:
        raise ValueError("ImageMagick is required to verify the downloaded image resolution")
    result = subprocess.run(
        [identify, "identify", "-format", "%w %h", f"{path}[0]"],
        capture_output=True,
        text=True,
        check=False,
        timeout=60,
    )
    match = re.fullmatch(r"\s*(\d+)\s+(\d+)\s*", result.stdout)
    if result.returncode != 0 or not match:
        raise ValueError("Could not read the downloaded image dimensions")
    return tuple(map(int, match.groups()))


def download(image, destination):
    if not safe_archive_url(image["downloadUrl"]):
        raise ValueError("Download URL is not from the official ESA/Webb archive")
    destination.mkdir(parents=True, exist_ok=True)
    slug = re.sub(r"[^\w.-]+", "-", image["title"], flags=re.UNICODE).strip("-._")[:90] or "webb-wallpaper"
    image_id = re.sub(r"[^\w.-]+", "-", image["id"])[:60]
    suffix = Path(urllib.parse.urlparse(image["downloadUrl"]).path).suffix.lower()
    if suffix not in {".jpg", ".jpeg", ".png", ".tif", ".tiff"}:
        suffix = ".tif"
    target = destination / f"{slug}-{image_id}{suffix}"
    if target.exists():
        try:
            if max(image_dimensions(target)) >= MIN_EDGE:
                return target
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        target.unlink(missing_ok=True)
    request = urllib.request.Request(image["downloadUrl"], headers={"User-Agent": USER_AGENT})
    total = 0
    with tempfile.NamedTemporaryFile(dir=destination, prefix=".webb-", delete=False) as output:
        temporary = Path(output.name)
        try:
            with urllib.request.urlopen(request, timeout=40) as response:
                while True:
                    chunk = response.read(1024 * 1024)
                    if not chunk:
                        break
                    total += len(chunk)
                    if total > MAX_DOWNLOAD_BYTES:
                        raise ValueError("Image exceeds the 2 GiB download limit")
                    output.write(chunk)
            dimensions = image_dimensions(temporary)
            if max(dimensions) < MIN_EDGE:
                raise ValueError(f"Downloaded image is {dimensions[0]} × {dimensions[1]} px, below the 7,680 px 8K threshold")
        except Exception:
            temporary.unlink(missing_ok=True)
            raise
    temporary.replace(target)
    return target


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    search_parser = commands.add_parser("search")
    search_parser.add_argument("source", choices=("webb",))
    search_parser.add_argument("query")
    search_parser.add_argument("page", type=int)
    search_parser.add_argument("request_id", type=int)
    download_parser = commands.add_parser("download")
    download_parser.add_argument("item_id")
    download_parser.add_argument("source", choices=("webb",))
    download_parser.add_argument("download_url")
    download_parser.add_argument("title")
    download_parser.add_argument("destination")
    args = parser.parse_args()
    try:
        if args.command == "search":
            result = search(args.query, args.page)
            result["requestId"] = args.request_id
        else:
            result = {"path": str(download({"id": args.item_id, "title": args.title, "downloadUrl": args.download_url}, Path(args.destination).expanduser()))}
        print(json.dumps({"ok": True, **result}, ensure_ascii=False))
    except (OSError, ValueError, urllib.error.URLError, json.JSONDecodeError) as error:
        response = {"ok": False, "error": str(error)[:300]}
        if args.command == "search":
            response["requestId"] = args.request_id
        print(json.dumps(response))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
