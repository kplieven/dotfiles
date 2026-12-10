#!/usr/bin/python3
"""Event-driven Hyprland special:scratchpad indicator for Waybar."""

import html
import json
import os
import signal
import socket
import sys
import time
from pathlib import Path

RELEVANT_EVENTS = (
    "openwindow>>",
    "closewindow>>",
    "movewindow>>",
    "movewindowv2>>",
    "activespecial>>",
    "activespecialv2>>",
    "workspace>>",
    "workspacev2>>",
    "focusedmon>>",
    "windowtitle>>",
    "windowtitlev2>>",
    "destroyworkspace>>",
    "destroyworkspacev2>>",
)


def find_hypr_dir() -> Path | None:
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    hypr_root = runtime / "hypr"
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if sig:
        candidate = hypr_root / sig
        if candidate.is_dir():
            return candidate
    if not hypr_root.is_dir():
        return None
    dirs = [p for p in hypr_root.iterdir() if p.is_dir() and (p / ".socket.sock").exists()]
    if not dirs:
        return None
    dirs.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return dirs[0]


def hypr_query_json(hypr_dir: Path, command: str):
    sock_path = str(hypr_dir / ".socket.sock")
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.settimeout(2.0)
        sock.connect(sock_path)
        sock.sendall(f"j/{command}".encode("utf-8"))
        chunks = []
        while True:
            data = sock.recv(65536)
            if not data:
                break
            chunks.append(data)
    return json.loads(b"".join(chunks).decode("utf-8"))


PALETTE_PATH = Path.home() / ".config" / "theme" / "current" / "palette.json"
DEFAULT_COLORS = {
    "fg": "#c8d3f5",
    "fg_dim": "#828bb8",
    "muted": "#636da6",
    "accent": "#82aaff",
    "teal": "#4fd6be",
}


def load_colors() -> dict[str, str]:
    colors = dict(DEFAULT_COLORS)
    try:
        data = json.loads(PALETTE_PATH.read_text(encoding="utf-8"))
        palette = data.get("colors", {})
        for key in DEFAULT_COLORS:
            if isinstance(palette.get(key), str):
                colors[key] = palette[key]
    except Exception:
        pass
    return colors


def build_payload(hypr_dir: Path) -> str:
    try:
        clients = hypr_query_json(hypr_dir, "clients") or []
        monitors = hypr_query_json(hypr_dir, "monitors") or []
    except Exception:
        return json.dumps({"text": "", "tooltip": "", "class": "empty"})

    sp_clients = [
        c for c in clients
        if c.get("workspace", {}).get("name") == "special:scratchpad"
    ]
    if not sp_clients:
        return json.dumps({"text": "", "tooltip": "", "class": "empty"})

    is_open = any(
        m.get("specialWorkspace", {}).get("name") == "special:scratchpad"
        for m in monitors
    )

    c = load_colors()
    lines = [
        f"<span color='{c['teal']}'><b>Scratchpad</b></span>"
        f"  <span color='{c['muted']}'>({len(sp_clients)})</span>"
    ]
    for client in sp_clients[:8]:
        app = html.escape(client.get("class") or "window")
        title = client.get("title") or ""
        if len(title) > 42:
            title = title[:41] + "…"
        title = html.escape(title)
        if title and title.lower() != app.lower():
            lines.append(
                f"<span color='{c['accent']}'>·</span>  "
                f"<span color='{c['fg']}'>{app}</span>  "
                f"<span color='{c['fg_dim']}'>{title}</span>"
            )
        else:
            lines.append(
                f"<span color='{c['accent']}'>·</span>  "
                f"<span color='{c['fg']}'>{app}</span>"
            )
    if len(sp_clients) > 8:
        lines.append(f"<span color='{c['muted']}'>… +{len(sp_clients) - 8} more</span>")
    lines.append(f"<span color='{c['muted']}'>Click or Alt+- to toggle</span>")

    classes = ["occupied", "active"] if is_open else ["occupied"]
    text = f"<span color='{c['teal']}' weight='normal' size='125%'>󰌨</span>  {len(sp_clients)}"
    return json.dumps({
        "text": text,
        "tooltip": "\n".join(lines),
        "class": classes,
    }, ensure_ascii=False)


def main() -> int:
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    signal.signal(signal.SIGINT, lambda *_: sys.exit(0))

    last_out = None

    def emit(hypr_dir: Path) -> None:
        nonlocal last_out
        out = build_payload(hypr_dir)
        if out != last_out:
            print(out, flush=True)
            last_out = out

    while True:
        hypr_dir = find_hypr_dir()
        if not hypr_dir:
            time.sleep(2.0)
            continue

        emit(hypr_dir)
        sock2_path = str(hypr_dir / ".socket2.sock")
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
                sock.connect(sock2_path)
                with sock.makefile("r", encoding="utf-8", errors="replace") as stream:
                    for line in stream:
                        if line.startswith(RELEVANT_EVENTS):
                            emit(hypr_dir)
        except BrokenPipeError:
            return 0
        except OSError:
            time.sleep(1.0)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
