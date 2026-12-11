#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Dotfiles theme switcher
#
# Renders a single palette from scripts/themes/<name>.json into untracked
# per-app color files under ~/.config/theme/current/ (and Waybar's
# config.jsonc from config.jsonc.tmpl), then live-reloads running apps.
#
# Usage:
#   config theme                      # interactive picker
#   config theme list                 # list available themes
#   config theme current              # print active theme name
#   config theme <name>               # switch theme and reload running apps
#   config theme apply [--no-reload]  # re-apply recorded (or default) theme
# =============================================================================

DOTFILES_DIR="$HOME/.dotfiles"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
THEMES_DIR="$SCRIPT_DIR/themes"
RENDERER="$SCRIPT_DIR/theme-render.py"
OUT_DIR="$HOME/.config/theme/current"
DEFAULT_THEME="tokyonight-moon"

# When invoked as `config theme`, git exports these into our environment,
# where they would hijack git calls below.
unset GIT_DIR GIT_WORK_TREE

# ---------------------------------------------------------------------------
# Colors & logging (matches config-init.sh / dependencies.sh)
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    DIM='\033[2m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' DIM='' BOLD='' RESET=''
fi

info() { echo -e "${BLUE}${BOLD}::${RESET} $*"; }
ok()   { echo -e "${GREEN}${BOLD}[OK]${RESET}    $*"; }
warn() { echo -e "${YELLOW}${BOLD}[SKIP]${RESET}  $*"; }
fail() { echo -e "${RED}${BOLD}[FAIL]${RESET}  $*" >&2; }

config() {
    git --git-dir="$DOTFILES_DIR" --work-tree="$HOME" "$@"
}

repo_exists() { [[ -d "$DOTFILES_DIR" ]]; }

# ---------------------------------------------------------------------------
# Theme discovery & metadata
# ---------------------------------------------------------------------------
declare -a THEME_IDS=()
declare -A THEME_NAMES=()
declare -A THEME_MODES=()
declare -A THEME_DESCS=()
declare -A THEME_SWATCHES=()

load_themes() {
    THEME_IDS=()
    [[ -d "$THEMES_DIR" ]] || { fail "Themes directory not found: $THEMES_DIR"; exit 1; }

    local line id name mode desc swatch
    while IFS=$'\t' read -r id name mode desc swatch; do
        [[ -n "$id" ]] || continue
        THEME_IDS+=("$id")
        THEME_NAMES[$id]="$name"
        THEME_MODES[$id]="$mode"
        THEME_DESCS[$id]="$desc"
        THEME_SWATCHES[$id]="$swatch"
    done < <(python3 - "$THEMES_DIR" <<'PY'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1])
for p in sorted(d.glob("*.json")):
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        continue
    c = data.get("colors", {})
    keys = ("bg", "accent", "accent2", "green", "yellow", "red", "teal")
    sw = " ".join(c.get(k, "") for k in keys if c.get(k))
    name = str(data.get("name", p.stem)).replace("\t", " ")
    mode = str(data.get("mode", "dark")).replace("\t", " ")
    desc = str(data.get("description", "")).replace("\t", " ")
    print(f"{p.stem}\t{name}\t{mode}\t{desc}\t{sw}")
PY
    )

    if [[ ${#THEME_IDS[@]} -eq 0 ]]; then
        fail "No theme palettes found in $THEMES_DIR"
        exit 1
    fi
}

is_theme() {
    local candidate="$1" id
    for id in "${THEME_IDS[@]}"; do
        [[ "$id" == "$candidate" ]] && return 0
    done
    return 1
}

recorded_theme() {
    local t=""
    if repo_exists; then
        t="$(config config --get dotfiles.theme 2>/dev/null || true)"
    fi
    if [[ -z "$t" && -f "$OUT_DIR/name" ]]; then
        t="$(head -n 1 "$OUT_DIR/name" 2>/dev/null | tr -d '[:space:]' || true)"
    fi
    printf '%s\n' "${t:-$DEFAULT_THEME}"
}

swatch_bar() {
    local id="$1"
    [[ -t 1 ]] || return 0
    local hex r g b out=""
    for hex in ${THEME_SWATCHES[$id]:-}; do
        hex="${hex#\#}"
        [[ ${#hex} -eq 6 ]] || continue
        r=$((16#${hex:0:2}))
        g=$((16#${hex:2:2}))
        b=$((16#${hex:4:2}))
        out+="\033[38;2;${r};${g};${b}m●\033[0m"
    done
    printf '%b' "$out"
}

# ---------------------------------------------------------------------------
# Reporting & interactive picker
# ---------------------------------------------------------------------------
show_list() {
    local active id marker sw mode_tag
    active="$(recorded_theme)"
    echo ""
    info "Available dotfiles themes:"
    echo ""
    for id in "${THEME_IDS[@]}"; do
        if [[ "$id" == "$active" ]]; then
            marker="${GREEN}${BOLD}●${RESET}"
        else
            marker="${DIM}○${RESET}"
        fi
        sw="$(swatch_bar "$id")"
        mode_tag="[${THEME_MODES[$id]:-dark}]"
        printf '  %b %b%-19s%b  %b%-7s%b  %b  %b%s%b\n' \
            "$marker" "$BOLD" "$id" "$RESET" "$DIM" "$mode_tag" "$RESET" "$sw" "$DIM" "${THEME_DESCS[$id]}" "$RESET"
    done
    echo ""
    echo -e "  Switch with: ${BOLD}config theme <name>${RESET}  or  ${BOLD}config theme${RESET}"
    echo ""
}

tty_available() {
    ( exec </dev/tty ) 2>/dev/null
}

show_menu() {
    local current="$1" active="$2" i id cursor marker sw mode_tag
    printf '\033[H\033[2J'
    echo ""
    info "Select dotfiles theme:"
    echo ""
    for i in "${!THEME_IDS[@]}"; do
        id="${THEME_IDS[$i]}"
        cursor=" "
        [[ "$i" -eq "$current" ]] && cursor="${BLUE}>${RESET}"
        if [[ "$id" == "$active" ]]; then
            marker="${GREEN}${BOLD}●${RESET}"
        else
            marker="${DIM}○${RESET}"
        fi
        sw="$(swatch_bar "$id")"
        mode_tag="[${THEME_MODES[$id]:-dark}]"
        printf ' %b %b%d%b) %b %b%-19s%b  %b%-7s%b  %b  %b%s%b\n' \
            "$cursor" "$BOLD" "$((i + 1))" "$RESET" "$marker" \
            "$BOLD" "$id" "$RESET" "$DIM" "$mode_tag" "$RESET" "$sw" "$DIM" "${THEME_DESCS[$id]}" "$RESET"
    done
    echo ""
    echo -e "  ${BOLD}↑/↓${RESET} Move    ${BOLD}Enter${RESET} Apply    ${BOLD}q${RESET} Cancel"
    echo ""
}

interactive_menu() {
    if ! tty_available; then
        fail "No terminal available for the theme picker."
        echo "Specify a theme directly, for example:"
        echo -e "  ${BOLD}config theme $DEFAULT_THEME${RESET}   or   ${BOLD}config theme list${RESET}"
        exit 1
    fi

    local active current=0 i total="${#THEME_IDS[@]}" key
    active="$(recorded_theme)"
    for i in "${!THEME_IDS[@]}"; do
        [[ "${THEME_IDS[$i]}" == "$active" ]] && current="$i" && break
    done

    printf '\033[?25l'
    trap 'printf "\033[?25h"' EXIT

    while true; do
        show_menu "$current" "$active"
        if ! IFS= read -rsn1 key </dev/tty; then
            echo ""
            warn "Input closed — aborted, nothing changed."
            exit 0
        fi
        if [[ "$key" == $'\x1b' ]]; then
            IFS= read -rsn2 key </dev/tty || true
            key=$'\x1b'"$key"
        fi
        case "$key" in
            "")
                SELECTED_THEME="${THEME_IDS[$current]}"
                break
                ;;
            q|Q)
                printf '\033[?25h'
                trap - EXIT
                warn "Aborted — theme unchanged ($active)."
                exit 0
                ;;
            $'\x1b[A'|k) current=$(( (current - 1 + total) % total )) ;;
            $'\x1b[B'|j) current=$(( (current + 1) % total )) ;;
            [1-9])
                if (( key >= 1 && key <= total )); then
                    current=$((key - 1))
                fi
                ;;
            *) ;;
        esac
    done

    printf '\033[?25h'
    trap - EXIT
}

# ---------------------------------------------------------------------------
# Live reload helpers
# ---------------------------------------------------------------------------
ensure_hypr_env() {
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        return 0
    fi
    local hypr_root="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr"
    [[ -d "$hypr_root" ]] || return 1
    local latest=""
    latest="$(ls -1t "$hypr_root" 2>/dev/null | head -n 1 || true)"
    [[ -n "$latest" && -S "$hypr_root/$latest/.socket.sock" ]] || return 1
    export HYPRLAND_INSTANCE_SIGNATURE="$latest"
    return 0
}

signal_pids() {
    local sig="$1" proc="$2" pids
    pids="$(pidof "$proc" 2>/dev/null || true)"
    [[ -n "$pids" ]] || return 1
    local pid signaled=0
    for pid in $pids; do
        if kill "-$sig" "$pid" 2>/dev/null; then
            signaled=1
        fi
    done
    (( signaled ))
}

restart_waybar() {
    local pids launcher="$SCRIPT_DIR/waybar.sh"
    [[ -x "$launcher" ]] || launcher=/usr/bin/waybar
    pids="$(pidof waybar 2>/dev/null || true)"
    [[ -n "$pids" ]] || return 1

    # Collect direct children and grandchildren before killing waybar so no
    # helper scripts survive if waybar was wedged.
    local -a descendants=()
    local pid child grand
    for pid in $pids; do
        while IFS= read -r child; do
            [[ -n "$child" ]] || continue
            descendants+=("$child")
            while IFS= read -r grand; do
                [[ -n "$grand" ]] && descendants+=("$grand")
            done < <(ps -eo pid=,ppid= | awk -v p="$child" '$2 == p {print $1}')
        done < <(ps -eo pid=,ppid= | awk -v p="$pid" '$2 == p {print $1}')
    done

    for pid in $pids; do
        kill "$pid" 2>/dev/null || true
    done

    local i alive
    for i in 1 2 3 4 5 6 7 8 9 10; do
        alive=0
        for pid in $pids; do
            kill -0 "$pid" 2>/dev/null && alive=1
        done
        (( alive == 0 )) && break
        sleep 0.1
    done

    for pid in $pids; do
        kill -9 "$pid" 2>/dev/null || true
    done
    for pid in "${descendants[@]}"; do
        kill "$pid" 2>/dev/null || true
    done

    if command -v hyprctl &>/dev/null && ensure_hypr_env; then
        hyprctl dispatch exec "systemd-cat --identifier=waybar \"$launcher\"" >/dev/null 2>&1
    else
        setsid "$launcher" >/dev/null 2>&1 </dev/null &
    fi
}

pick_installed_dir() {
    local kind="$1"; shift
    local name base
    local -a roots=()
    if [[ "$kind" == "theme" ]]; then
        roots=("$HOME/.themes" "$HOME/.local/share/themes" "/usr/share/themes")
    else
        roots=("$HOME/.icons" "$HOME/.local/share/icons" "/usr/share/icons")
    fi
    for name in "$@"; do
        for base in "${roots[@]}"; do
            if [[ -d "$base/$name" ]]; then
                printf '%s\n' "$name"
                return 0
            fi
        done
    done
    return 1
}

apply_system_appearance() {
    local mode="$1"
    command -v gsettings &>/dev/null || return 1
    gsettings writable org.gnome.desktop.interface color-scheme >/dev/null 2>&1 || return 1

    local scheme gtk_theme icon_theme
    if [[ "$mode" == "light" ]]; then
        scheme="prefer-light"
        gtk_theme="$(pick_installed_dir theme Graphite-Light Adwaita Yaru || echo Adwaita)"
        icon_theme="$(pick_installed_dir icon Tela-light Tela Adwaita || echo Adwaita)"
    else
        scheme="prefer-dark"
        gtk_theme="$(pick_installed_dir theme Graphite-Dark Adwaita-dark Yaru-dark || echo Adwaita-dark)"
        icon_theme="$(pick_installed_dir icon Tela-dark Yaru-dark Adwaita || echo Adwaita)"
    fi

    gsettings set org.gnome.desktop.interface color-scheme "$scheme" 2>/dev/null || return 1
    gsettings set org.gnome.desktop.interface gtk-theme "$gtk_theme" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme "$icon_theme" 2>/dev/null || true
    return 0
}

reload_apps() {
    local -a reloaded=()
    local mode="dark"
    [[ -f "$OUT_DIR/mode" ]] && mode="$(head -n 1 "$OUT_DIR/mode" | tr -d '[:space:]')"

    if apply_system_appearance "$mode"; then
        reloaded+=("system($mode)")
    fi

    # Apply Hyprland color keywords directly instead of `hyprctl reload` so
    # clamshell monitors (eDP-1) never flicker and wedge Waybar.
    if command -v hyprctl &>/dev/null && ensure_hypr_env && [[ -f "$OUT_DIR/hypr-batch.txt" ]]; then
        if hyprctl --batch "$(cat "$OUT_DIR/hypr-batch.txt")" >/dev/null 2>&1; then
            reloaded+=("hyprland")
        fi
    fi

    if restart_waybar; then
        reloaded+=("waybar")
    fi

    if command -v swaync-client &>/dev/null && pidof swaync >/dev/null 2>&1; then
        if swaync-client -rs >/dev/null 2>&1; then
            reloaded+=("swaync")
        fi
    fi

    if signal_pids USR1 kitty; then
        reloaded+=("kitty")
    fi

    if signal_pids USR1 nvim; then
        reloaded+=("nvim")
    fi

    if [[ ${#reloaded[@]} -gt 0 ]]; then
        ok "Reloaded: ${reloaded[*]}"
    fi
}

# ---------------------------------------------------------------------------
# Apply
# ---------------------------------------------------------------------------
apply_theme() {
    local theme="$1" do_reload="$2"
    if ! is_theme "$theme"; then
        fail "Unknown theme: $theme"
        echo "Available themes: ${THEME_IDS[*]}" >&2
        exit 1
    fi

    local palette="$THEMES_DIR/$theme.json"
    python3 "$RENDERER" "$palette" "$OUT_DIR"

    if repo_exists; then
        config config dotfiles.theme "$theme"
        config config alias.theme "!bash $HOME/scripts/theme.sh"
    fi

    ok "Applied theme: ${THEME_NAMES[$theme]} ($theme)"
    if [[ "$do_reload" == "true" ]]; then
        reload_apps
    fi
}

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
usage() {
    echo "Usage: config theme [OPTIONS] [SUBCOMMAND | <name>]"
    echo ""
    echo "Subcommands:"
    echo "  (none)            Open interactive theme picker"
    echo "  list              List available themes"
    echo "  current           Print the active theme name"
    echo "  apply             Re-render the recorded theme (default: $DEFAULT_THEME)"
    echo "  <name>            Switch to <name> and reload running apps"
    echo ""
    echo "Options:"
    echo "  --no-reload       Render theme files without reloading running apps"
    echo "  --help, -h        Show this help message"
}

DO_RELOAD=true
MODE="menu"
SELECTED_THEME=""

parse_args() {
    local -a pos=()
    local arg
    for arg in "$@"; do
        case "$arg" in
            --no-reload) DO_RELOAD=false ;;
            --help|-h) usage; exit 0 ;;
            -*)
                fail "Unknown option: $arg"
                usage >&2
                exit 1
                ;;
            *) pos+=("$arg") ;;
        esac
    done

    if [[ ${#pos[@]} -eq 0 ]]; then
        MODE="menu"
        return 0
    fi
    if [[ ${#pos[@]} -gt 1 ]]; then
        fail "Unexpected extra arguments: ${pos[*]:1}"
        usage >&2
        exit 1
    fi

    case "${pos[0]}" in
        list)    MODE="list" ;;
        current) MODE="current" ;;
        apply)   MODE="apply" ;;
        *)
            MODE="set"
            SELECTED_THEME="${pos[0]}"
            ;;
    esac
}

parse_args "$@"
load_themes

case "$MODE" in
    list)
        show_list
        ;;
    current)
        recorded_theme
        ;;
    apply)
        apply_theme "$(recorded_theme)" "$DO_RELOAD"
        ;;
    set)
        apply_theme "$SELECTED_THEME" "$DO_RELOAD"
        ;;
    menu)
        interactive_menu
        apply_theme "$SELECTED_THEME" "$DO_RELOAD"
        ;;
esac
