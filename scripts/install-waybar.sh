#!/usr/bin/env bash
set -euo pipefail

WAYBAR_REV=1b6b8026a20a1c12a0a97c3c017631c0324b9991
LAYER_SHELL_REV=fd88ba666c18ff65ea786bf7b2e270d840030817
PREFIX="$HOME/.local/opt/waybar-0.16.0-gtk-layer-shell-0.10.1"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/waybar"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null && pwd)"
JOBS=2
IF_NEEDED=false

usage() {
    echo "Usage: bash scripts/install-waybar.sh [--jobs N] [--if-needed]"
}

while (( $# )); do
    case "$1" in
        --jobs)
            if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
                echo "--jobs requires a positive integer" >&2
                exit 2
            fi
            JOBS="$2"
            shift 2
            ;;
        --help|-h) usage; exit 0 ;;
        --if-needed) IF_NEEDED=true; shift ;;
        *) usage >&2; exit 2 ;;
    esac
done

install_launcher() {
    mkdir -p "$HOME/.local/bin"
    local launcher="$HOME/.local/bin/waybar"
    if [[ -e "$launcher" || -L "$launcher" ]]; then
        if [[ "$(readlink -f -- "$launcher")" != "$SCRIPT_DIR/waybar.sh" ]]; then
            echo "Not replacing existing launcher: $launcher" >&2
            return 1
        fi
    else
        ln -s "$SCRIPT_DIR/waybar.sh" "$launcher"
    fi
}

if $IF_NEEDED && [[ -x "$PREFIX/bin/waybar" && -r "$PREFIX/lib/libgtk-layer-shell.so.0" ]]; then
    install_launcher
    bash "$SCRIPT_DIR/waybar.sh" --version
    echo "Fixed Waybar is already installed; skipping build."
    exit 0
fi

ensure_dependencies() {
    local tool missing=0
    for tool in curl meson ninja cc c++ pkg-config; do
        command -v "$tool" >/dev/null || missing=1
    done
    if ! pkg-config --exists gtk+-3.0 gtkmm-3.0 jsoncpp fmt spdlog \
        wayland-client wayland-server wayland-protocols xkbregistry \
        dbusmenu-gtk3-0.4 playerctl libpipewire-0.3 libpulse libnl-3.0 \
        libnl-genl-3.0 libudev catch2; then
        missing=1
    fi
    (( missing )) || return 0
    sudo -A apt-get install -y --no-install-recommends \
        build-essential curl meson ninja-build pkg-config python3 \
        libgtk-3-dev libgtkmm-3.0-dev libjsoncpp-dev libfmt-dev libspdlog-dev \
        libwayland-dev wayland-protocols libxkbregistry-dev \
        libdbusmenu-gtk3-dev libplayerctl-dev libpipewire-0.3-dev \
        libpulse-dev libnl-3-dev libnl-genl-3-dev libudev-dev catch2
}

fetch_source() {
    local repo="$1" rev="$2" dest="$3"
    [[ -f "$dest/meson.build" ]] && return 0
    local archive="$CACHE/$rev.tar.gz"
    curl --fail --location --retry 2 --proto '=https' --tlsv1.2 \
        "https://codeload.github.com/$repo/tar.gz/$rev" -o "$archive"
    mkdir -p "$dest"
    tar -xzf "$archive" --strip-components=1 -C "$dest"
}

configure() {
    local build="$1" source="$2"
    shift 2
    local -a options=()
    [[ ! -f "$build/meson-private/coredata.dat" ]] || options+=(--reconfigure)
    meson setup "${options[@]}" "$build" "$source" --prefix="$PREFIX" \
        --libdir=lib --buildtype=release --wrap-mode=nofallback "$@"
}

ensure_dependencies
mkdir -p "$CACHE" "$PREFIX"
exec 9>"$CACHE/install.lock"
flock -n 9 || { echo "Another Waybar installation is running" >&2; exit 1; }

layer_source="$CACHE/gtk-layer-shell-$LAYER_SHELL_REV"
waybar_source="$CACHE/waybar-$WAYBAR_REV"
fetch_source wmww/gtk-layer-shell "$LAYER_SHELL_REV" "$layer_source"
fetch_source Alexays/Waybar "$WAYBAR_REV" "$waybar_source"

configure "$layer_source/build" "$layer_source" \
    -Dintrospection=false -Dvapi=false -Dtests=true
meson compile -C "$layer_source/build" -j "$JOBS"
meson test -C "$layer_source/build" --no-rebuild --print-errorlogs \
    --num-processes "$JOBS" test-immediate-close test-monitor-destroyed-before-configure
meson install -C "$layer_source/build" --no-rebuild

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
export LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
configure "$waybar_source/build" "$waybar_source" \
    -Dsystemd=disabled -Dman-pages=disabled -Dtests=enabled \
    -Ddbusmenu-gtk=enabled -Dlibnl=enabled -Dlibudev=enabled \
    -Dpulseaudio=enabled -Dmpris=enabled -Dpipewire=enabled -Drfkill=enabled \
    -Dlibinput=disabled -Dlibevdev=disabled -Dupower_glib=disabled \
    -Dmpd=disabled -Djack=disabled -Dwireplumber=disabled -Dsndio=disabled \
    -Dcava=disabled -Dgps=disabled -Dwwan=disabled \
    -Dniri=false -Dmango=false -Dumbriel=false
meson compile -C "$waybar_source/build" -j "$JOBS"
meson test -C "$waybar_source/build" --no-rebuild --print-errorlogs --num-processes "$JOBS"
meson install -C "$waybar_source/build" --no-rebuild

install_launcher
bash "$SCRIPT_DIR/waybar.sh" --version
echo "Installed privately in $PREFIX; system packages were not replaced."
