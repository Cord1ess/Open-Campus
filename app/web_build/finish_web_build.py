#!/usr/bin/env python3
"""Get a finished `flutter build web` output ready to publish:

  1. add the section catalogue, so that the app can read it while the server sleeps;
  2. add a Content-Security-Policy to index.html;
  3. write sw.js, which keeps the app's files on the device (see service_worker.js).

GitHub Pages can't send response headers, so the policy is a <meta> tag. All this is
done after the build, not in app/web, because `flutter run` injects scripts and a debug
socket that the policy would block, and files that change must not be kept.

Usage:
    python app/web_build/finish_web_build.py [--build app/build/web] [--api https://<host>]

Pass --api when the app was built with a different OC_API_BASE.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[2]
API_CONFIG = ROOT / "app" / "lib" / "core" / "api" / "api_config.dart"
CATALOG = ROOT / "backend" / "data" / "section_catalog.json"
WORKER = Path(__file__).with_name("service_worker.js")

# The engine fetches fallback fonts (e.g. for Bengali names) from here.
FONT_HOST = "https://fonts.gstatic.com"

# What the page loads, whichever engine it uses. The worker picks the engine.
KEPT = re.compile(
    r"index\.html|boot\.js|flutter_bootstrap\.js|manifest\.json|favicon\.png"
    r"|main\.dart\.(js|mjs|wasm)|canvaskit/.*\.(js|wasm)"
    r"|assets/.*\.(ttf|otf|frag|json|bin)|icons/Icon-192\.png")


def default_api() -> str:
    """The hosted backend the app uses unless told otherwise."""
    found = re.search(r"_hosted\s*=\s*'(https://[\w.-]+)'", API_CONFIG.read_text(encoding="utf-8"))
    if not found:
        sys.exit(f"Couldn't find the hosted backend in {API_CONFIG.name}; pass --api.")
    return found[1]


def sha256(data: bytes) -> str:
    return f"sha256-{base64.b64encode(hashlib.sha256(data).digest()).decode()}"


def policy(api: str, inline_scripts: list[str]) -> str:
    allowed = "".join(f" '{sha256(script.encode())}'" for script in inline_scripts)
    return "; ".join([
        "default-src 'none'",
        f"script-src 'self' 'wasm-unsafe-eval'{allowed}",
        "worker-src 'self' blob:",
        f"connect-src 'self' {api} {FONT_HOST}",
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data: blob:",
        f"font-src 'self' data: {FONT_HOST}",
        "manifest-src 'self'",
        "base-uri 'self'",
        "form-action 'self'",
        "object-src 'none'",
    ])


def add_policy(index: Path, api: str) -> None:
    html = index.read_text(encoding="utf-8")
    if "Content-Security-Policy" in html:
        sys.exit(f"{index} already has a policy.")
    inline = re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", html, re.S)
    tag = f'<meta http-equiv="Content-Security-Policy" content="{policy(api, inline)}">'
    html, n = re.subn(r'(<meta charset="UTF-8">)', lambda m: f"{m[1]}\n  {tag}", html, count=1)
    if n != 1:
        sys.exit("Couldn't find the charset tag to put the policy after.")
    index.write_text(html, encoding="utf-8", newline="\n")


def add_worker(build: Path) -> int:
    """Write sw.js. Must come last: it holds the hash of every file."""
    files = {
        path: sha256((build / path).read_bytes())
        for path in sorted(f.relative_to(build).as_posix() for f in build.rglob("*") if f.is_file())
        if KEPT.fullmatch(path)
    }
    script = WORKER.read_text(encoding="utf-8")
    placeholder = "{/* path: hash */}"
    if script.count(placeholder) != 1:
        sys.exit(f"{WORKER.name} has no place for the file list.")
    script = script.replace(placeholder, json.dumps(files, indent=1))
    (build / "sw.js").write_text(script, encoding="utf-8", newline="\n")
    return len(files)


def main() -> int:
    ap = argparse.ArgumentParser(description="Get a finished web build ready to publish.")
    ap.add_argument("--build", type=Path, default=ROOT / "app" / "build" / "web")
    ap.add_argument("--api", help="API origin, if not the hosted default")
    args = ap.parse_args()

    api = urlparse(args.api or default_api())
    if api.scheme not in ("http", "https") or not api.netloc:
        sys.exit("--api must be a full http(s) URL.")
    (args.build / "data").mkdir(exist_ok=True)
    shutil.copyfile(CATALOG, args.build / "data" / CATALOG.name)
    add_policy(args.build / "index.html", f"{api.scheme}://{api.netloc}")
    count = add_worker(args.build)
    print(f"{args.build}: added the catalogue, the policy and a worker for {count} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
