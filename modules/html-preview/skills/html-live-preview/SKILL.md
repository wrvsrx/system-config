---
name: html-live-preview
description: Serve self-contained HTML feedback reports, diagrams, comparisons, media galleries, or interactive prototypes over a shared loopback live-reload server (`html-live-preview`). Use on remote devboxes or hosts without persistent web file serving (`dufs`), or whenever iterative browser live reload is helpful.
---

# HTML Live Preview

Use `html-live-preview` to present rich visual feedback in a browser on a single shared loopback port (`127.0.0.1`, default `18423`) with automatic SSE live reload. A single fixed port lets remote devbox users forward one port once (via IDE port forwarding or `ssh -L`) and view every agent preview—including the live index dashboard at `http://127.0.0.1:<port>/`.

## When to use (and precedence)

- **Use** for feedback that reads substantially better in a browser than in a terminal: visual comparisons, tables/charts, architecture diagrams, image/video reviews, design proposals, or interactive HTML prototypes.
- **Do not use** for short plain-text answers or routine source-code edits.
- **Host-rule precedence**: If global host rules define a persistent web preview link for files under a synced/shared folder (such as `dufs` HTTPS links for `Documents/`), prefer that mechanism for persistent static deliverables in those folders. Use `html-live-preview` on hosts without it (such as company devboxes) or when iterative live reload is needed.

## Standard workflow

1. **Allocate a managed preview directory and start/reuse the shared server:**

   ```bash
   html-live-preview serve --name <slug> --title "<Human Title>"
   ```

   This creates `$XDG_CACHE_HOME/html-live-preview/<slug>/` (default `~/.cache/html-live-preview/<slug>/`), starts the loopback daemon on demand if not already running, and prints `url`, `dir`, and `dashboard`. Use `--json` when parsing programmatically.

   To preview an existing dedicated directory or HTML file instead of a managed directory:

   ```bash
   html-live-preview serve /path/to/preview-dir --name <slug> --title "<Human Title>"
   html-live-preview serve /path/to/preview-dir/report.html --name <slug>
   ```

2. **Write the HTML and assets inside the served directory:**
   - Write `index.html` (or the `--entry` file) and sibling assets (`./chart.svg`, `./demo.mp4`, `./data.json`) inside the returned `dir`.
   - Keep temporary feedback pages out of the user's Git working tree so `git status` stays clean.
   - **Never add manual reload scripts** to the HTML file: the server automatically injects a lightweight SSE live-reload script into served HTML responses (append `?raw=1` if you ever need uninjected HTML).

3. **Return the exact preview URL printed by the command:**
   - Share `http://127.0.0.1:<port>/<slug>/` (and optionally the dashboard `http://127.0.0.1:<port>/` when multiple previews are active).
   - Never bind `0.0.0.0` or report LAN IPs; always keep preview URLs on `127.0.0.1` for safe local and devbox port forwarding.

## HTML authoring guidelines

- **Offline and self-contained**: Do not depend on external CDNs (such as unpkg, jsdelivr, or Google Fonts) so pages render reliably behind corporate proxies or offline networks. Inline CSS/JS or place local assets beside `index.html`.
- **Relative media links**: Reference images and videos via relative paths (`<img src="./before.png">`, `<video src="./clip.mp4" controls muted loop playsinline>`) instead of Base64-embedding large files. The server supports HTTP `Range` requests for smooth video seeking and sends `Cache-Control: no-store`.
- **Clean presentation**: Ensure readable typography, responsive layout, clear contrast in light and dark modes, and zero JS console errors. If a local browser inspection tool (such as `chrome-devtools-cli`) is available and the page uses non-trivial layout or JS, verify it before handing off.

## Security and lifecycle

- `html-live-preview` enforces `127.0.0.1` binding, blocks path traversal outside the registered preview root, and refuses to mount broad shared roots (`/`, `/tmp`, `$HOME`). Always place preview files in a dedicated subdirectory.
- When auto-started on demand (e.g., on devboxes without `systemd --user`), the daemon automatically exits after the configured idle timeout once no browser tabs remain connected.
- Useful management commands:
  - `html-live-preview list [--prune]` — inspect active previews
  - `html-live-preview status` — check daemon PID, port, and log file
  - `html-live-preview remove <slug> [--delete]` — unregister a preview (`--delete` also removes managed cache directories)
  - `html-live-preview stop` — stop the loopback daemon manually
