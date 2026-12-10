#!/usr/bin/env bash
set -euo pipefail

# Toggle off if already open
if pids=$(pidof wlogout 2>/dev/null); then
    kill $pids
    exit 0
fi

# Center a consistent 3x2 grid on the currently focused monitor
read -r mon_w mon_h < <(
    hyprctl monitors -j 2>/dev/null | jq -r '
        (map(select(.focused == true))[0] // .[0])
        | "\((.width / .scale) | floor) \((.height / .scale) | floor)"
    ' || echo "1920 1080"
)

mon_w=${mon_w:-1920}
mon_h=${mon_h:-1080}

grid_w=580
grid_h=372

mx=$(( (mon_w - grid_w) / 2 ))
my=$(( (mon_h - grid_h) / 2 ))
(( mx < 40 )) && mx=40
(( my < 40 )) && my=40

exec wlogout \
    -b 3 \
    -c 16 \
    -r 16 \
    -L "$mx" \
    -R "$mx" \
    -T "$my" \
    -B "$my" \
    -p layer-shell
