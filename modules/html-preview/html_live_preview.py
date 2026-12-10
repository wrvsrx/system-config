#!/usr/bin/env python3
"""Shared loopback HTTP server with SSE live reload for HTML feedback previews."""

from __future__ import annotations

import argparse
import contextlib
import errno
import fcntl
import hashlib
import html
import http
import http.server
import json
import mimetypes
import os
import re
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

SERVICE_NAME = "html-live-preview"
BIND_HOST = "127.0.0.1"
DEFAULT_PORT = 18423
DEFAULT_IDLE_TIMEOUT = 7200
POLL_INTERVAL_SECONDS = 0.5
SSE_KEEPALIVE_SECONDS = 15.0
MAX_INJECT_BYTES = 16 * 1024 * 1024
MAX_SCAN_FILES = 2000
STREAM_CHUNK_BYTES = 64 * 1024

SLUG_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
RESERVED_SLUGS = {"_preview", "_index"}
SKIP_DIRS = {".git", "node_modules", ".venv", "__pycache__", "target", ".worktrees"}

EXTRA_MIME_TYPES: dict[str, str] = {
    ".avif": "image/avif",
    ".css": "text/css; charset=utf-8",
    ".csv": "text/csv; charset=utf-8",
    ".gif": "image/gif",
    ".htm": "text/html; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".ico": "image/x-icon",
    ".jpeg": "image/jpeg",
    ".jpg": "image/jpeg",
    ".js": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".md": "text/markdown; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".mov": "video/quicktime",
    ".mp3": "audio/mpeg",
    ".mp4": "video/mp4",
    ".ogg": "audio/ogg",
    ".pdf": "application/pdf",
    ".png": "image/png",
    ".svg": "image/svg+xml",
    ".ttf": "font/ttf",
    ".txt": "text/plain; charset=utf-8",
    ".wasm": "application/wasm",
    ".wav": "audio/wav",
    ".webm": "video/webm",
    ".webp": "image/webp",
    ".woff": "font/woff",
    ".woff2": "font/woff2",
    ".xml": "application/xml; charset=utf-8",
}

BODY_CLOSE_RE = re.compile(rb"</body\s*>", re.IGNORECASE)
HTML_CLOSE_RE = re.compile(rb"</html\s*>", re.IGNORECASE)


def get_cache_dir() -> Path:
    override = os.environ.get("HTML_LIVE_PREVIEW_CACHE_DIR")
    if override:
        return Path(override).expanduser()
    xdg_cache = os.environ.get("XDG_CACHE_HOME")
    base = Path(xdg_cache).expanduser() if xdg_cache else Path.home() / ".cache"
    return base / SERVICE_NAME


def get_state_dir() -> Path:
    override = os.environ.get("HTML_LIVE_PREVIEW_STATE_DIR")
    if override:
        return Path(override).expanduser()
    xdg_state = os.environ.get("XDG_STATE_HOME")
    base = (
        Path(xdg_state).expanduser() if xdg_state else Path.home() / ".local" / "state"
    )
    return base / SERVICE_NAME


def get_default_port() -> int:
    raw = os.environ.get("HTML_LIVE_PREVIEW_PORT", str(DEFAULT_PORT))
    try:
        port = int(raw)
        if 1 <= port <= 65535:
            return port
    except ValueError:
        pass
    return DEFAULT_PORT


def get_default_idle_timeout() -> int:
    raw = os.environ.get("HTML_LIVE_PREVIEW_IDLE_TIMEOUT", str(DEFAULT_IDLE_TIMEOUT))
    try:
        timeout = int(raw)
        if timeout >= 0:
            return timeout
    except ValueError:
        pass
    return DEFAULT_IDLE_TIMEOUT


def forbidden_mount_roots() -> set[Path]:
    candidates = [
        Path("/"),
        Path("/tmp"),
        Path("/var/tmp"),
        Path("/home"),
        Path("/Users"),
        Path("/etc"),
        Path("/var"),
        Path("/usr"),
        Path("/root"),
        Path.home(),
    ]
    roots: set[Path] = set()
    for candidate in candidates:
        roots.add(candidate)
        try:
            roots.add(candidate.resolve())
        except OSError:
            pass
    return roots


def validate_slug(slug: str) -> str:
    if not SLUG_RE.match(slug) or slug in RESERVED_SLUGS:
        raise ValueError(
            f"invalid preview name {slug!r}: use 1-64 characters from [A-Za-z0-9._-] "
            "starting with an alphanumeric character"
        )
    return slug


def sanitize_slug(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "-", raw.strip()).strip(".-_")
    if not cleaned:
        cleaned = f"preview-{time.strftime('%Y%m%d-%H%M%S')}"
    cleaned = cleaned[:64]
    if cleaned in RESERVED_SLUGS or not SLUG_RE.match(cleaned):
        cleaned = f"p-{cleaned}"[:64]
    return validate_slug(cleaned)


def routes_file_path(state_dir: Path) -> Path:
    return state_dir / "routes.json"


def pid_file_path(state_dir: Path) -> Path:
    return state_dir / "daemon.pid"


def log_file_path(state_dir: Path) -> Path:
    return state_dir / "server.log"


@contextlib.contextmanager
def file_lock(lock_path: Path):
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("a+", encoding="utf-8") as fp:
        fcntl.flock(fp.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fp.fileno(), fcntl.LOCK_UN)


def load_routes_unlocked(state_dir: Path) -> dict[str, dict[str, Any]]:
    path = routes_file_path(state_dir)
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    routes = data.get("routes")
    if not isinstance(routes, dict):
        return {}
    return {
        str(k): v
        for k, v in routes.items()
        if isinstance(k, str) and isinstance(v, dict)
    }


def save_routes_unlocked(state_dir: Path, routes: dict[str, dict[str, Any]]) -> None:
    state_dir.mkdir(parents=True, exist_ok=True)
    path = routes_file_path(state_dir)
    payload = (
        json.dumps({"version": 1, "routes": routes}, indent=2, sort_keys=True) + "\n"
    )
    fd, tmp_name = tempfile.mkstemp(
        prefix=".routes-", suffix=".tmp", dir=str(state_dir)
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as tmp_fp:
            tmp_fp.write(payload)
            tmp_fp.flush()
            os.fsync(tmp_fp.fileno())
        os.replace(tmp_name, path)
    except Exception:
        with contextlib.suppress(OSError):
            os.unlink(tmp_name)
        raise


def load_routes(state_dir: Path) -> dict[str, dict[str, Any]]:
    with file_lock(state_dir / "routes.lock"):
        return load_routes_unlocked(state_dir)


def route_url(port: int, slug: str, entry: str = "index.html") -> str:
    quoted_slug = urllib.parse.quote(slug, safe="")
    clean_entry = entry.lstrip("/")
    if not clean_entry or clean_entry == "index.html":
        return f"http://{BIND_HOST}:{port}/{quoted_slug}/"
    quoted_entry = "/".join(
        urllib.parse.quote(part, safe="") for part in clean_entry.split("/") if part
    )
    return f"http://{BIND_HOST}:{port}/{quoted_slug}/{quoted_entry}"


def guess_content_type(path: Path) -> str:
    ext = path.suffix.lower()
    if ext in EXTRA_MIME_TYPES:
        return EXTRA_MIME_TYPES[ext]
    guessed, _ = mimetypes.guess_type(str(path))
    if not guessed:
        return "application/octet-stream"
    if guessed.startswith("text/") and "charset=" not in guessed:
        return f"{guessed}; charset=utf-8"
    return guessed


def build_reload_snippet(slug: str) -> bytes:
    slug_js = json.dumps(slug)
    script = (
        '\n<script data-html-live-preview="1">\n'
        "(() => {\n"
        "  if (window.__htmlLivePreviewConnected) return;\n"
        "  window.__htmlLivePreviewConnected = true;\n"
        f'  const es = new EventSource("/_preview/events?slug=" + encodeURIComponent({slug_js}));\n'
        '  es.addEventListener("reload", () => window.location.reload());\n'
        '  window.addEventListener("beforeunload", () => es.close());\n'
        "})();\n"
        "</script>\n"
    )
    return script.encode("utf-8")


def inject_reload_script(data: bytes, slug: str) -> bytes:
    snippet = build_reload_snippet(slug)
    matches = list(BODY_CLOSE_RE.finditer(data))
    if matches:
        idx = matches[-1].start()
        return data[:idx] + snippet + data[idx:]
    matches = list(HTML_CLOSE_RE.finditer(data))
    if matches:
        idx = matches[-1].start()
        return data[:idx] + snippet + data[idx:]
    return data + snippet


def compute_dir_signature(root: Path) -> str:
    if not root.exists():
        return "missing"
    hasher = hashlib.blake2b(digest_size=12)
    count = 0
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        filenames.sort()
        rel_dir = os.path.relpath(dirpath, root)
        hasher.update(rel_dir.encode("utf-8", errors="surrogateescape"))
        hasher.update(b"\0")
        for filename in filenames:
            full_path = os.path.join(dirpath, filename)
            try:
                st = os.stat(full_path)
            except OSError:
                continue
            hasher.update(filename.encode("utf-8", errors="surrogateescape"))
            hasher.update(f":{st.st_mtime_ns}:{st.st_size}\n".encode("ascii"))
            count += 1
            if count >= MAX_SCAN_FILES:
                hasher.update(b"truncated")
                return hasher.hexdigest()
    return hasher.hexdigest()


def compute_routes_signature(state_dir: Path) -> str:
    path = routes_file_path(state_dir)
    try:
        st = path.stat()
        return f"{st.st_mtime_ns}:{st.st_size}"
    except OSError:
        return "missing"


def parse_byte_range(header: str, file_size: int) -> tuple[int, int] | None:
    """Parse a single HTTP byte Range header. Returns None if invalid/unsatisfiable."""
    value = header.strip()
    if not value.startswith("bytes="):
        return None
    spec = value[len("bytes=") :].strip()
    if "," in spec or "-" not in spec:
        return None
    start_s, end_s = spec.split("-", 1)
    start_s = start_s.strip()
    end_s = end_s.strip()
    if file_size <= 0:
        return None
    try:
        if not start_s:
            suffix = int(end_s)
            if suffix <= 0:
                return None
            start = max(0, file_size - suffix)
            end = file_size - 1
        else:
            start = int(start_s)
            end = int(end_s) if end_s else file_size - 1
    except ValueError:
        return None
    if start < 0 or end < start or start >= file_size:
        return None
    end = min(end, file_size - 1)
    return (start, end)


def render_dashboard(port: int, routes: dict[str, dict[str, Any]]) -> bytes:
    items = sorted(
        routes.values(),
        key=lambda r: float(r.get("updated_at", 0.0)),
        reverse=True,
    )
    rows: list[str] = []
    for item in items:
        slug = str(item.get("slug", ""))
        title = str(item.get("title") or slug)
        root_str = str(item.get("root", ""))
        entry = str(item.get("entry") or "index.html")
        exists = Path(root_str).is_dir()
        href = urllib.parse.urlsplit(route_url(port, slug, entry)).path
        updated = float(item.get("updated_at", 0.0))
        updated_str = (
            time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(updated))
            if updated > 0
            else "-"
        )
        badge_cls = "ok" if exists else "warn"
        badge_txt = "ready" if exists else "missing"
        rows.append(
            f"""
            <a class="card" href="{html.escape(href)}">
              <div class="card-head">
                <span class="title">{html.escape(title)}</span>
                <span class="badge {badge_cls}">{badge_txt}</span>
              </div>
              <div class="meta"><code>/{html.escape(slug)}/</code> &middot; updated {html.escape(updated_str)}</div>
              <div class="path">{html.escape(root_str)}</div>
            </a>
            """
        )

    body_content = (
        "\n".join(rows)
        if rows
        else '<div class="empty">No previews published yet. Run <code>html-live-preview serve --name demo</code> to create one.</div>'
    )
    doc = f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>HTML Live Preview</title>
  <style>
    :root {{
      color-scheme: dark light;
      --bg: #111318;
      --card: #1a1e27;
      --border: #2a3140;
      --text: #e6ebf5;
      --muted: #98a4bc;
      --accent: #7aa2f7;
      --ok: #3fb950;
      --warn: #d29922;
    }}
    @media (prefers-color-scheme: light) {{
      :root {{
        --bg: #f6f8fa;
        --card: #ffffff;
        --border: #d0d7de;
        --text: #1f2328;
        --muted: #59636e;
        --accent: #0969da;
        --ok: #1a7f37;
        --warn: #9a6700;
      }}
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.5;
    }}
    main {{
      max-width: 880px;
      margin: 0 auto;
      padding: 32px 20px 56px;
    }}
    h1 {{
      margin: 0 0 6px;
      font-size: 1.5rem;
    }}
    .sub {{
      margin: 0 0 24px;
      color: var(--muted);
      font-size: 0.92rem;
    }}
    .grid {{
      display: grid;
      gap: 12px;
    }}
    .card {{
      display: block;
      text-decoration: none;
      color: inherit;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 16px 18px;
      transition: border-color 0.15s ease;
    }}
    .card:hover {{
      border-color: var(--accent);
    }}
    .card-head {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 12px;
    }}
    .title {{
      font-weight: 600;
      font-size: 1.02rem;
    }}
    .badge {{
      font-size: 0.75rem;
      font-weight: 600;
      padding: 2px 8px;
      border-radius: 999px;
      border: 1px solid currentColor;
    }}
    .badge.ok {{ color: var(--ok); }}
    .badge.warn {{ color: var(--warn); }}
    .meta {{
      margin-top: 6px;
      color: var(--muted);
      font-size: 0.86rem;
    }}
    .path {{
      margin-top: 4px;
      color: var(--muted);
      font-size: 0.8rem;
      font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
      word-break: break-all;
    }}
    .empty {{
      background: var(--card);
      border: 1px dashed var(--border);
      border-radius: 10px;
      padding: 24px;
      color: var(--muted);
    }}
    code {{
      font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    }}
  </style>
</head>
<body>
  <main>
    <h1>HTML Live Preview</h1>
    <p class="sub">Listening on <code>http://{BIND_HOST}:{port}/</code> &middot; auto-reloads when previews change.</p>
    <div class="grid">
      {body_content}
    </div>
  </main>
</body>
</html>
"""
    return inject_reload_script(doc.encode("utf-8"), "_index")


def render_directory_listing(slug: str, rel_url_path: str, directory: Path) -> bytes:
    entries: list[str] = []
    try:
        children = sorted(
            directory.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower())
        )
    except OSError:
        children = []
    for child in children:
        if child.name in SKIP_DIRS:
            continue
        suffix = "/" if child.is_dir() else ""
        href = urllib.parse.quote(child.name, safe="") + suffix
        label = child.name + suffix
        entries.append(
            f'<li><a href="{html.escape(href)}">{html.escape(label)}</a></li>'
        )

    items_html = (
        "\n".join(entries)
        if entries
        else "<li class='muted'>Empty directory (waiting for files...)</li>"
    )
    doc = f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Index of {html.escape(rel_url_path)}</title>
  <style>
    body {{
      font-family: ui-sans-serif, system-ui, -apple-system, sans-serif;
      max-width: 760px;
      margin: 32px auto;
      padding: 0 20px;
      line-height: 1.6;
    }}
    ul {{ list-style: none; padding: 0; }}
    li {{ padding: 4px 0; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; }}
    .muted {{ opacity: 0.65; }}
  </style>
</head>
<body>
  <h2>Index of {html.escape(rel_url_path)}</h2>
  <p><a href="/">&larr; All previews</a></p>
  <ul>
    {items_html}
  </ul>
</body>
</html>
"""
    return inject_reload_script(doc.encode("utf-8"), slug)


class PreviewHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self,
        server_address: tuple[str, int],
        state_dir: Path,
        idle_timeout: int,
    ) -> None:
        self.state_dir = state_dir
        self.idle_timeout = idle_timeout
        self.shutdown_event = threading.Event()
        self._activity_lock = threading.Lock()
        self._last_activity = time.monotonic()
        self._active_sse = 0
        super().__init__(server_address, PreviewRequestHandler)

    def touch_activity(self) -> None:
        with self._activity_lock:
            self._last_activity = time.monotonic()

    def sse_enter(self) -> None:
        with self._activity_lock:
            self._active_sse += 1
            self._last_activity = time.monotonic()

    def sse_exit(self) -> None:
        with self._activity_lock:
            self._active_sse = max(0, self._active_sse - 1)
            self._last_activity = time.monotonic()

    def is_idle_expired(self) -> bool:
        if self.idle_timeout <= 0:
            return False
        with self._activity_lock:
            if self._active_sse > 0:
                return False
            return (time.monotonic() - self._last_activity) >= self.idle_timeout


class PreviewRequestHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server: PreviewHTTPServer

    def log_message(self, format: str, *args: Any) -> None:
        msg = format % args
        if "/_preview/health" in msg:
            return
        ts = time.strftime("%Y-%m-%d %H:%M:%S")
        sys.stderr.write(f"[{ts}] {self.address_string()} {msg}\n")
        sys.stderr.flush()

    def _send_bytes(
        self,
        status: int,
        body: bytes,
        content_type: str,
        head_only: bool = False,
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        if not head_only and body:
            self.wfile.write(body)

    def _send_error_text(
        self, status: int, message: str, head_only: bool = False
    ) -> None:
        self._send_bytes(
            status,
            (message + "\n").encode("utf-8"),
            "text/plain; charset=utf-8",
            head_only=head_only,
        )

    def do_HEAD(self) -> None:
        self._handle_request(head_only=True)

    def do_GET(self) -> None:
        self._handle_request(head_only=False)

    def _handle_request(self, head_only: bool) -> None:
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path
        query = urllib.parse.parse_qs(parsed.query)

        if path == "/_preview/health":
            routes = load_routes(self.server.state_dir)
            payload = json.dumps(
                {
                    "service": SERVICE_NAME,
                    "pid": os.getpid(),
                    "host": BIND_HOST,
                    "port": self.server.server_port,
                    "state_dir": str(self.server.state_dir.resolve()),
                    "routes": len(routes),
                }
            ).encode("utf-8")
            self._send_bytes(
                http.HTTPStatus.OK,
                payload,
                "application/json; charset=utf-8",
                head_only=head_only,
            )
            return

        self.server.touch_activity()

        if path == "/_preview/events":
            if head_only:
                self._send_bytes(
                    http.HTTPStatus.OK,
                    b"",
                    "text/event-stream; charset=utf-8",
                    head_only=True,
                )
                return
            slug = (query.get("slug") or [""])[0]
            self._handle_sse(slug)
            return

        if path in {"/", "/index.html"}:
            routes = load_routes(self.server.state_dir)
            body = render_dashboard(self.server.server_port, routes)
            self._send_bytes(
                http.HTTPStatus.OK,
                body,
                "text/html; charset=utf-8",
                head_only=head_only,
            )
            return

        trimmed = path.lstrip("/")
        if "/" not in trimmed:
            slug = urllib.parse.unquote(trimmed)
            routes = load_routes(self.server.state_dir)
            if slug not in routes:
                self._send_error_text(
                    http.HTTPStatus.NOT_FOUND,
                    f"preview not found: {slug}",
                    head_only=head_only,
                )
                return
            location = f"/{urllib.parse.quote(slug, safe='')}/"
            if parsed.query:
                location += f"?{parsed.query}"
            self._send_bytes(
                http.HTTPStatus.FOUND,
                b"",
                "text/plain; charset=utf-8",
                head_only=head_only,
                extra_headers={"Location": location},
            )
            return

        slug_raw, rel_raw = trimmed.split("/", 1)
        slug = urllib.parse.unquote(slug_raw)
        routes = load_routes(self.server.state_dir)
        route = routes.get(slug)
        if route is None:
            self._send_error_text(
                http.HTTPStatus.NOT_FOUND,
                f"preview not found: {slug}",
                head_only=head_only,
            )
            return

        mount_root = Path(str(route.get("root", "")))
        if not mount_root.is_dir():
            self._send_error_text(
                http.HTTPStatus.NOT_FOUND,
                f"preview directory no longer exists: {mount_root}",
                head_only=head_only,
            )
            return
        resolved_root = mount_root.resolve()

        rel_decoded = urllib.parse.unquote(rel_raw)
        if "\x00" in rel_decoded:
            self._send_error_text(
                http.HTTPStatus.BAD_REQUEST, "invalid path", head_only=head_only
            )
            return

        rel_parts = [p for p in rel_decoded.split("/") if p]
        candidate = resolved_root.joinpath(*rel_parts) if rel_parts else resolved_root
        try:
            resolved_target = candidate.resolve()
        except OSError:
            self._send_error_text(
                http.HTTPStatus.NOT_FOUND, "file not found", head_only=head_only
            )
            return

        if not resolved_target.is_relative_to(resolved_root):
            self._send_error_text(
                http.HTTPStatus.FORBIDDEN,
                "path escapes preview root",
                head_only=head_only,
            )
            return

        if resolved_target.is_dir():
            if not path.endswith("/"):
                location = path + "/"
                if parsed.query:
                    location += f"?{parsed.query}"
                self._send_bytes(
                    http.HTTPStatus.FOUND,
                    b"",
                    "text/plain; charset=utf-8",
                    head_only=head_only,
                    extra_headers={"Location": location},
                )
                return

            preferred_names: list[str] = []
            if not rel_parts:
                entry = str(route.get("entry") or "index.html").lstrip("/")
                if entry:
                    preferred_names.append(entry)
            if "index.html" not in preferred_names:
                preferred_names.append("index.html")

            for name in preferred_names:
                try:
                    entry_target = (resolved_target / name).resolve()
                except OSError:
                    continue
                if entry_target.is_file() and entry_target.is_relative_to(
                    resolved_root
                ):
                    self._serve_file(
                        entry_target,
                        slug=slug,
                        raw_mode=("1" in query.get("raw", [])),
                        head_only=head_only,
                    )
                    return

            listing = render_directory_listing(slug, path, resolved_target)
            self._send_bytes(
                http.HTTPStatus.OK,
                listing,
                "text/html; charset=utf-8",
                head_only=head_only,
            )
            return

        if not resolved_target.is_file():
            self._send_error_text(
                http.HTTPStatus.NOT_FOUND, "file not found", head_only=head_only
            )
            return

        self._serve_file(
            resolved_target,
            slug=slug,
            raw_mode=("1" in query.get("raw", [])),
            head_only=head_only,
        )

    def _serve_file(
        self,
        file_path: Path,
        *,
        slug: str,
        raw_mode: bool,
        head_only: bool,
    ) -> None:
        try:
            st = file_path.stat()
        except OSError:
            self._send_error_text(
                http.HTTPStatus.NOT_FOUND, "file not found", head_only=head_only
            )
            return

        content_type = guess_content_type(file_path)
        range_header = self.headers.get("Range")

        if (
            content_type.startswith("text/html")
            and not raw_mode
            and not range_header
            and st.st_size <= MAX_INJECT_BYTES
        ):
            try:
                raw_bytes = file_path.read_bytes()
            except OSError:
                self._send_error_text(
                    http.HTTPStatus.INTERNAL_SERVER_ERROR,
                    "failed to read file",
                    head_only=head_only,
                )
                return
            injected = inject_reload_script(raw_bytes, slug)
            self._send_bytes(
                http.HTTPStatus.OK,
                injected,
                content_type,
                head_only=head_only,
            )
            return

        file_size = st.st_size
        start = 0
        end = file_size - 1
        status = int(http.HTTPStatus.OK)
        extra_headers = {"Accept-Ranges": "bytes"}

        if range_header:
            parsed_range = parse_byte_range(range_header, file_size)
            if parsed_range is None:
                self._send_bytes(
                    http.HTTPStatus.REQUESTED_RANGE_NOT_SATISFIABLE,
                    b"",
                    "text/plain; charset=utf-8",
                    head_only=head_only,
                    extra_headers={"Content-Range": f"bytes */{file_size}"},
                )
                return
            start, end = parsed_range
            status = int(http.HTTPStatus.PARTIAL_CONTENT)
            extra_headers["Content-Range"] = f"bytes {start}-{end}/{file_size}"

        length = max(0, end - start + 1) if file_size > 0 else 0
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(length))
        self.send_header("Cache-Control", "no-store")
        for k, v in extra_headers.items():
            self.send_header(k, v)
        self.end_headers()

        if head_only or length == 0:
            return

        try:
            with file_path.open("rb") as fp:
                fp.seek(start)
                remaining = length
                while remaining > 0:
                    chunk = fp.read(min(STREAM_CHUNK_BYTES, remaining))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _current_signature(self, slug: str) -> str:
        if slug == "_index":
            return compute_routes_signature(self.server.state_dir)
        routes = load_routes(self.server.state_dir)
        route = routes.get(slug)
        if not route:
            return "removed"
        return compute_dir_signature(Path(str(route.get("root", ""))))

    def _handle_sse(self, slug: str) -> None:
        if slug != "_index":
            try:
                validate_slug(slug)
            except ValueError:
                self._send_error_text(http.HTTPStatus.BAD_REQUEST, "invalid slug")
                return

        self.send_response(http.HTTPStatus.OK)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "keep-alive")
        self.send_header("X-Accel-Buffering", "no")
        self.end_headers()

        self.server.sse_enter()
        try:
            self.wfile.write(b": connected\n\n")
            self.wfile.flush()
            last_sig = self._current_signature(slug)
            last_ping = time.monotonic()

            while not self.server.shutdown_event.wait(POLL_INTERVAL_SECONDS):
                sig = self._current_signature(slug)
                now = time.monotonic()
                if sig != last_sig:
                    last_sig = sig
                    last_ping = now
                    self.server.touch_activity()
                    self.wfile.write(f"event: reload\ndata: {sig}\n\n".encode())
                    self.wfile.flush()
                elif now - last_ping >= SSE_KEEPALIVE_SECONDS:
                    last_ping = now
                    self.wfile.write(b": keepalive\n\n")
                    self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError, OSError):
            pass
        finally:
            self.server.sse_exit()


def fetch_health(port: int, timeout: float = 1.0) -> dict[str, Any] | None:
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    req = urllib.request.Request(f"http://{BIND_HOST}:{port}/_preview/health")
    try:
        with opener.open(req, timeout=timeout) as resp:
            if resp.status != 200:
                return None
            data = json.loads(resp.read().decode("utf-8"))
            if isinstance(data, dict):
                return data
            return None
    except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError):
        return None


def is_port_in_use(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.3)
        return sock.connect_ex((BIND_HOST, port)) == 0


def ensure_daemon(
    port: int, idle_timeout: int, state_dir: Path, cache_dir: Path
) -> dict[str, Any]:
    resolved_state = str(state_dir.resolve())
    with file_lock(state_dir / "daemon.lock"):
        health = fetch_health(port)
        if health and health.get("service") == SERVICE_NAME:
            if health.get("state_dir") == resolved_state:
                return health
            raise RuntimeError(
                f"port {port} is served by another {SERVICE_NAME} instance "
                f"(state_dir={health.get('state_dir')}); pass --port to choose another port"
            )
        if is_port_in_use(port):
            raise RuntimeError(
                f"port {port} on {BIND_HOST} is already in use by another process; "
                "pass --port to choose another port"
            )

        state_dir.mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env["HTML_LIVE_PREVIEW_STATE_DIR"] = str(state_dir)
        env["HTML_LIVE_PREVIEW_CACHE_DIR"] = str(cache_dir)
        cmd = [
            sys.executable,
            str(Path(__file__).resolve()),
            "daemon",
            "--port",
            str(port),
            "--idle-timeout",
            str(idle_timeout),
        ]
        log_path = log_file_path(state_dir)
        with log_path.open("a", encoding="utf-8") as log_fp:
            proc = subprocess.Popen(
                cmd,
                stdin=subprocess.DEVNULL,
                stdout=log_fp,
                stderr=log_fp,
                env=env,
                start_new_session=True,
                close_fds=True,
            )

        deadline = time.monotonic() + 5.0
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                tail = ""
                with contextlib.suppress(OSError):
                    lines = log_path.read_text(
                        encoding="utf-8", errors="replace"
                    ).splitlines()
                    tail = "\n".join(lines[-10:])
                raise RuntimeError(
                    f"preview daemon exited immediately (code {proc.returncode})."
                    + (f"\nLog tail:\n{tail}" if tail else "")
                )
            health = fetch_health(port, timeout=0.3)
            if (
                health
                and health.get("service") == SERVICE_NAME
                and health.get("state_dir") == resolved_state
            ):
                return health
            time.sleep(0.05)

        raise RuntimeError(
            f"timed out waiting for preview daemon on http://{BIND_HOST}:{port}/ "
            f"(see {log_path})"
        )


def cmd_daemon(args: argparse.Namespace) -> int:
    state_dir = get_state_dir()
    state_dir.mkdir(parents=True, exist_ok=True)

    server = PreviewHTTPServer((BIND_HOST, args.port), state_dir, args.idle_timeout)
    pid_path = pid_file_path(state_dir)
    pid_payload = json.dumps(
        {
            "pid": os.getpid(),
            "port": server.server_port,
            "state_dir": str(state_dir.resolve()),
            "started_at": time.time(),
        }
    )
    pid_path.write_text(pid_payload + "\n", encoding="utf-8")

    def request_shutdown(_signum: int, _frame: Any) -> None:
        server.shutdown_event.set()
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, request_shutdown)
    signal.signal(signal.SIGINT, request_shutdown)

    def watchdog() -> None:
        interval = min(5.0, max(0.5, args.idle_timeout / 4.0))
        while not server.shutdown_event.wait(interval):
            if server.is_idle_expired():
                server.shutdown_event.set()
                server.shutdown()
                return

    if args.idle_timeout > 0:
        threading.Thread(target=watchdog, daemon=True).start()

    ts = time.strftime("%Y-%m-%d %H:%M:%S")
    sys.stderr.write(
        f"[{ts}] {SERVICE_NAME} listening on http://{BIND_HOST}:{server.server_port}/ "
        f"(pid={os.getpid()}, idle_timeout={args.idle_timeout}s)\n"
    )
    sys.stderr.flush()

    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        server.shutdown_event.set()
        server.server_close()
        with contextlib.suppress(OSError, json.JSONDecodeError):
            if pid_path.exists():
                info = json.loads(pid_path.read_text(encoding="utf-8"))
                if info.get("pid") == os.getpid():
                    pid_path.unlink()
    return 0


def cmd_serve(args: argparse.Namespace) -> int:
    state_dir = get_state_dir()
    cache_dir = get_cache_dir()
    cache_dir.mkdir(parents=True, exist_ok=True)
    resolved_cache = cache_dir.resolve()

    if args.path is None:
        slug = (
            validate_slug(args.name)
            if args.name
            else sanitize_slug(f"preview-{time.strftime('%Y%m%d-%H%M%S')}")
        )
        root = (resolved_cache / slug).resolve()
        root.mkdir(parents=True, exist_ok=True)
        entry = args.entry or "index.html"
        managed = True
    else:
        target = Path(args.path).expanduser()
        if not target.exists():
            raise RuntimeError(
                f"path does not exist: {target} "
                "(omit PATH to create a managed preview directory)"
            )
        resolved = target.resolve()
        if resolved.is_file():
            root = resolved.parent
            entry = args.entry or resolved.name
            default_name = (
                root.name if resolved.stem.lower() == "index" else resolved.stem
            )
        elif resolved.is_dir():
            root = resolved
            entry = args.entry or "index.html"
            default_name = root.name
        else:
            raise RuntimeError(f"unsupported path type: {resolved}")

        if root in forbidden_mount_roots():
            raise RuntimeError(
                f"refusing to expose sensitive/shared directory {root}; "
                "place preview files in a dedicated subdirectory or omit PATH"
            )
        slug = validate_slug(args.name) if args.name else sanitize_slug(default_name)
        managed = root.is_relative_to(resolved_cache)

    now = time.time()
    with file_lock(state_dir / "routes.lock"):
        routes = load_routes_unlocked(state_dir)
        existing = routes.get(slug, {})
        record = {
            "slug": slug,
            "root": str(root),
            "entry": entry,
            "managed": managed,
            "title": args.title or existing.get("title") or slug,
            "created_at": existing.get("created_at", now),
            "updated_at": now,
        }
        routes[slug] = record
        save_routes_unlocked(state_dir, routes)

    health = ensure_daemon(args.port, args.idle_timeout, state_dir, cache_dir)
    url = route_url(args.port, slug, entry)
    index_url = f"http://{BIND_HOST}:{args.port}/"

    result = {
        "slug": slug,
        "url": url,
        "index_url": index_url,
        "dir": str(root),
        "entry": entry,
        "managed": managed,
        "pid": health.get("pid"),
        "port": args.port,
    }
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f"url: {url}")
        print(f"dir: {root}")
        print(f"dashboard: {index_url}")
    return 0


def cmd_list(args: argparse.Namespace) -> int:
    state_dir = get_state_dir()
    with file_lock(state_dir / "routes.lock"):
        routes = load_routes_unlocked(state_dir)
        if args.prune:
            pruned = {
                slug: rec
                for slug, rec in routes.items()
                if Path(str(rec.get("root", ""))).is_dir()
            }
            if len(pruned) != len(routes):
                save_routes_unlocked(state_dir, pruned)
                routes = pruned

    items = sorted(
        routes.values(),
        key=lambda r: float(r.get("updated_at", 0.0)),
        reverse=True,
    )
    enriched = [
        {
            **item,
            "url": route_url(
                args.port, str(item["slug"]), str(item.get("entry") or "index.html")
            ),
            "exists": Path(str(item.get("root", ""))).is_dir(),
        }
        for item in items
    ]
    if args.json:
        print(json.dumps(enriched, indent=2))
        return 0
    if not enriched:
        print("no previews registered")
        return 0
    for item in enriched:
        status = "ready" if item["exists"] else "missing"
        print(f"{item['slug']} [{status}] {item['url']} -> {item['root']}")
    return 0


def cmd_remove(args: argparse.Namespace) -> int:
    slug = validate_slug(args.slug)
    state_dir = get_state_dir()
    cache_dir = get_cache_dir().resolve()
    removed: dict[str, Any] | None = None

    with file_lock(state_dir / "routes.lock"):
        routes = load_routes_unlocked(state_dir)
        removed = routes.pop(slug, None)
        if removed is not None:
            save_routes_unlocked(state_dir, routes)

    if removed is None:
        raise RuntimeError(f"preview not found: {slug}")

    deleted_dir = False
    if args.delete:
        root = Path(str(removed.get("root", ""))).resolve()
        if root.is_relative_to(cache_dir) and root != cache_dir and root.is_dir():
            import shutil

            shutil.rmtree(root)
            deleted_dir = True
        else:
            sys.stderr.write(
                f"note: refusing to delete unmanaged directory {root}; route removed only\n"
            )

    print(f"removed {slug}" + (" (deleted managed directory)" if deleted_dir else ""))
    return 0


def cmd_status(args: argparse.Namespace) -> int:
    state_dir = get_state_dir()
    health = fetch_health(args.port)
    running = bool(
        health
        and health.get("service") == SERVICE_NAME
        and health.get("state_dir") == str(state_dir.resolve())
    )
    routes = load_routes(state_dir)
    info = {
        "running": running,
        "port": args.port,
        "url": f"http://{BIND_HOST}:{args.port}/",
        "pid": health.get("pid") if running and health else None,
        "routes": len(routes),
        "state_dir": str(state_dir),
        "cache_dir": str(get_cache_dir()),
        "log_file": str(log_file_path(state_dir)),
    }
    if args.json:
        print(json.dumps(info, indent=2))
    else:
        state_str = f"running (pid {info['pid']})" if running else "stopped"
        print(f"status: {state_str}")
        print(f"dashboard: {info['url']}")
        print(f"routes: {info['routes']}")
        print(f"log: {info['log_file']}")
    return 0 if running else 1


def cmd_stop(args: argparse.Namespace) -> int:
    state_dir = get_state_dir()
    health = fetch_health(args.port)
    resolved_state = str(state_dir.resolve())
    pid: int | None = None

    if (
        health
        and health.get("service") == SERVICE_NAME
        and health.get("state_dir") == resolved_state
        and isinstance(health.get("pid"), int)
    ):
        pid = int(health["pid"])
    else:
        pid_path = pid_file_path(state_dir)
        if pid_path.exists():
            with contextlib.suppress(OSError, json.JSONDecodeError):
                data = json.loads(pid_path.read_text(encoding="utf-8"))
                if data.get("state_dir") == resolved_state and isinstance(
                    data.get("pid"), int
                ):
                    pid = int(data["pid"])

    if pid is None:
        print("not running")
        return 0

    try:
        os.kill(pid, signal.SIGTERM)
    except OSError as exc:
        if exc.errno == errno.ESRCH:
            with contextlib.suppress(OSError):
                pid_file_path(state_dir).unlink()
            print("not running")
            return 0
        raise

    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        if fetch_health(args.port, timeout=0.2) is None:
            print(f"stopped (pid {pid})")
            return 0
        time.sleep(0.05)

    raise RuntimeError(f"timed out waiting for pid {pid} to exit")


def build_parser() -> argparse.ArgumentParser:
    default_port = get_default_port()
    default_idle = get_default_idle_timeout()

    parser = argparse.ArgumentParser(
        prog=SERVICE_NAME,
        description="Shared loopback HTML live-preview server for agent feedback.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_serve = sub.add_parser(
        "serve",
        help="Register a preview directory or HTML file and ensure the server is running.",
    )
    p_serve.add_argument(
        "path",
        nargs="?",
        help="Directory or HTML file to serve. Omit to create a managed cache directory.",
    )
    p_serve.add_argument(
        "--name", help="URL slug for the preview (e.g. architecture-review)."
    )
    p_serve.add_argument("--title", help="Human-readable title shown on the dashboard.")
    p_serve.add_argument(
        "--entry", help="Entry HTML filename (defaults to index.html or passed file)."
    )
    p_serve.add_argument(
        "--port", type=int, default=default_port, help="Loopback TCP port."
    )
    p_serve.add_argument(
        "--idle-timeout",
        type=int,
        default=default_idle,
        help="Idle shutdown timeout in seconds when auto-starting the daemon.",
    )
    p_serve.add_argument("--json", action="store_true", help="Emit JSON output.")
    p_serve.set_defaults(func=cmd_serve)

    p_list = sub.add_parser("list", help="List registered preview routes.")
    p_list.add_argument(
        "--port", type=int, default=default_port, help="Loopback TCP port."
    )
    p_list.add_argument(
        "--prune",
        action="store_true",
        help="Remove routes whose directory no longer exists.",
    )
    p_list.add_argument("--json", action="store_true", help="Emit JSON output.")
    p_list.set_defaults(func=cmd_list)

    p_remove = sub.add_parser("remove", help="Remove a registered preview route.")
    p_remove.add_argument("slug", help="Preview slug to remove.")
    p_remove.add_argument(
        "--delete",
        action="store_true",
        help="Also delete the directory if it is inside the managed preview cache.",
    )
    p_remove.set_defaults(func=cmd_remove)

    p_status = sub.add_parser(
        "status", help="Show server status and active route count."
    )
    p_status.add_argument(
        "--port", type=int, default=default_port, help="Loopback TCP port."
    )
    p_status.add_argument("--json", action="store_true", help="Emit JSON output.")
    p_status.set_defaults(func=cmd_status)

    p_stop = sub.add_parser("stop", help="Stop the running loopback preview daemon.")
    p_stop.add_argument(
        "--port", type=int, default=default_port, help="Loopback TCP port."
    )
    p_stop.set_defaults(func=cmd_stop)

    p_daemon = sub.add_parser(
        "daemon", help="Run the preview HTTP server in the foreground."
    )
    p_daemon.add_argument(
        "--port", type=int, default=default_port, help="Loopback TCP port."
    )
    p_daemon.add_argument(
        "--idle-timeout",
        type=int,
        default=default_idle,
        help="Exit after this many seconds with no requests or SSE clients (0 disables).",
    )
    p_daemon.set_defaults(func=cmd_daemon)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return int(args.func(args))
    except (RuntimeError, ValueError) as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
