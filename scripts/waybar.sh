#!/usr/bin/env bash
set -euo pipefail

prefix="$HOME/.local/opt/waybar-0.16.0-gtk-layer-shell-0.10.1"
if [[ -x "$prefix/bin/waybar" && -r "$prefix/lib/libgtk-layer-shell.so.0" ]]; then
    export LD_LIBRARY_PATH="$prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    exec "$prefix/bin/waybar" "$@"
fi

exec /usr/bin/waybar "$@"
