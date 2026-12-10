#!/usr/bin/env bash
set -uo pipefail

INTERNAL="eDP-1"
ACTION="${1:-sync}"
LOCK_FILE="/tmp/hypr-lid.lock"

read_monitor_state() {
    # Outputs two space-separated integers: <external_enabled_count> <internal_is_disabled (0|1)>
    local raw
    raw="$(hyprctl monitors all -j 2>/dev/null)" || return 1
    /usr/bin/python3 -c '
import json, sys
internal = sys.argv[1]
try:
    mons = json.loads(sys.argv[2])
except Exception:
    sys.exit(1)
ext = sum(1 for m in mons if m.get("name") != internal and not m.get("disabled", False))
int_dis = 1 if any(m.get("name") == internal and m.get("disabled", False) for m in mons) else 0
print(f"{ext} {int_dis}")
' "$INTERNAL" "$raw" 2>/dev/null
}

lid_is_closed() {
    grep -qi closed /proc/acpi/button/lid/*/state 2>/dev/null
}

enable_internal() {
    hyprctl keyword monitor "${INTERNAL}, preferred, auto, 1" >/dev/null 2>&1 || true
    hyprctl dispatch dpms on "${INTERNAL}" >/dev/null 2>&1 || true
}

disable_internal() {
    hyprctl keyword monitor "${INTERNAL}, disable" >/dev/null 2>&1 || true
}

sync_once() {
    local state ext int_dis
    state="$(read_monitor_state)" || return 1
    read -r ext int_dis <<< "$state"

    if lid_is_closed && [ "$ext" -gt 0 ]; then
        if [ "$int_dis" -eq 0 ]; then
            disable_internal
        fi
    else
        if [ "$int_dis" -eq 1 ]; then
            enable_internal
        else
            hyprctl dispatch dpms on "${INTERNAL}" >/dev/null 2>&1 || true
        fi
    fi
}

with_lock() {
    exec 9>"$LOCK_FILE"
    flock -w 5 9 || return 0
    "$@"
    exec 9>&-
}

close_once() {
    local state ext int_dis
    state="$(read_monitor_state)" || return 0
    read -r ext int_dis <<< "$state"
    if [ "$ext" -gt 0 ] && [ "$int_dis" -eq 0 ]; then
        disable_internal
    fi
}

case "$ACTION" in
    close)
        with_lock close_once
        ;;
    open)
        with_lock enable_internal
        ;;
    sync|init)
        with_lock sync_once || true
        ;;
    wake)
        # Resume can race with DRM/libseat and NVIDIA restore; sync immediately and re-verify
        for delay in 0 0.8 2.0; do
            [ "$delay" != "0" ] && sleep "$delay"
            with_lock sync_once || true
            hyprctl dispatch dpms on >/dev/null 2>&1 || true
        done
        ;;
esac
