#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Dotfiles dependency installer
# Ubuntu/Debian only — run before config-init.sh
#
# Usage:
#   Interactive:  ./dependencies.sh
#   Install all:  ./dependencies.sh --all
#   Selective:    ./dependencies.sh --shell --nvim --rust
#   Curl pipe:    curl -fsSL <url> | bash  (opens the same interactive menu)
#
# Once the dotfiles are installed, the same script is reachable as:
#   config dependencies [--all|--shell|--nvim|...]
# =============================================================================

# When invoked as `config dependencies`, git exports these into our
# environment, where they would hijack the git clones below.
unset GIT_DIR GIT_WORK_TREE

# ---------------------------------------------------------------------------
# Colors
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' BOLD='' RESET=''
fi

# ---------------------------------------------------------------------------
# Logging helpers
# ---------------------------------------------------------------------------
info()  { echo -e "${BLUE}${BOLD}::${RESET} $*"; }
ok()    { echo -e "${GREEN}${BOLD}[OK]${RESET}    $*"; }
warn()  { echo -e "${YELLOW}${BOLD}[SKIP]${RESET}  $*"; }
fail()  { echo -e "${RED}${BOLD}[FAIL]${RESET}  $*"; }
already() { echo -e "${GREEN}${BOLD}[HAVE]${RESET}  $*"; }

# ---------------------------------------------------------------------------
# User input helper — works even when stdin is a pipe (reads from /dev/tty)
# ---------------------------------------------------------------------------
prompt() {
    local message="$1" default="$2" reply input_fd=0 status=0
    if [[ ! -t 0 ]]; then
        if ! { exec {input_fd}</dev/tty; } 2>/dev/null; then
            warn "No terminal available; using $default for $message" >&2
            printf '%s\n' "$default"
            return 0
        fi
    fi
    # stdout is captured by the caller; only terminal-open errors are suppressed.
    printf '%b%s%b [%s]: ' "$BOLD" "$message" "$RESET" "$default" >&2
    IFS= read -r -u "$input_fd" reply || status=$?
    if [[ "$input_fd" != 0 ]]; then
        exec {input_fd}<&-
    fi
    if [[ "$status" != 0 ]]; then
        fail "Could not read input for $message" >&2
        return 1
    fi
    printf '%s\n' "${reply:-$default}"
}

confirm() {
    local message="$1" reply
    if [[ -t 0 ]]; then
        read -rp "$(echo -e "${BOLD}${message}${RESET} [Y/n]: ")" reply
    else
        read -rp "$(echo -e "${BOLD}${message}${RESET} [Y/n]: ")" reply </dev/tty 2>/dev/null || reply="y"
    fi
    [[ "${reply,,}" != "n" ]]
}

# ---------------------------------------------------------------------------
# Rust CLI tools
#
# Several categories need a binary that ships as a Rust crate. Rather than
# compile them — a full toolchain and many minutes — fetch the upstream
# prebuilt release with cargo-binstall. Binaries land in ~/.local/bin, which
# .profile already puts on PATH, so they work whether or not the Rust
# category was selected.
# ---------------------------------------------------------------------------
BINSTALL_ROOT="$HOME/.local"

ensure_cargo_binstall() {
    if command -v cargo-binstall &>/dev/null; then
        warn "cargo-binstall already installed"
        return 0
    fi

    sudo apt-get install -y curl
    curl -L --proto '=https' --tlsv1.2 -sSf \
        https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh | bash

    # The installer self-installs into $CARGO_HOME/bin, which is not on PATH
    # when rustup was never run on this machine.
    export PATH="$HOME/.cargo/bin:$PATH"

    if ! command -v cargo-binstall &>/dev/null; then
        fail "cargo-binstall installation failed"
        return 1
    fi

    ok "cargo-binstall installed"
}

# Binary names a crate installed, read from cargo's tracking file. Crate name
# and binary name often differ (ripgrep -> rg, bottom -> btm, rm-improved -> rip).
crate_binaries() {
    local crate="$1" toml="$BINSTALL_ROOT/.crates.toml"
    [[ -f "$toml" ]] || return 0
    sed -n "s/^\"$crate [^\"]*\" = \[\(.*\)\]$/\1/p" "$toml" | tr -d '\" ' | tr ',' '\n'
}

# ~/.cargo/bin precedes ~/.local/bin in the default PATH, so a leftover
# cargo-installed copy keeps winning after we install a newer one.
warn_shadowed_binaries() {
    local crate="$1" name
    [[ -d "$HOME/.cargo/bin" ]] || return 0

    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        if [[ -e "$HOME/.cargo/bin/$name" ]]; then
            warn "$name is also in ~/.cargo/bin, which precedes ~/.local/bin on PATH — remove the old copy with: rm ~/.cargo/bin/$name"
        fi
    done < <(crate_binaries "$crate")
}

# install_cargo_tools <crate>...
install_cargo_tools() {
    ensure_cargo_binstall || return 1

    mkdir -p "$BINSTALL_ROOT/bin"

    local binstall_args=(-y --root "$BINSTALL_ROOT")
    # Without cargo there is nothing to fall back to, so fail fast rather than
    # start a source build that cannot finish.
    if ! command -v cargo &>/dev/null; then
        binstall_args+=(--disable-strategies compile)
    fi

    local tool failed=0
    for tool in "$@"; do
        if cargo-binstall "${binstall_args[@]}" "$tool"; then
            ok "$tool (prebuilt)"
            warn_shadowed_binaries "$tool"
        else
            fail "$tool"
            failed=1
        fi
    done

    return "$failed"
}

install_0xproto_font() {
    local font_dir="$HOME/.local/share/fonts/0xProtoNerdFont"
    mkdir -p "$font_dir"
    if compgen -G "$font_dir/0xProtoNerdFont*.ttf" > /dev/null; then
        warn "0xProto Nerd Font already installed"
    else
        local nf_version
        nf_version=$(curl -s "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" | grep -Po '"tag_name": *"\K[^"]*')
        local font_zip="/tmp/0xProto.zip"

        if [[ -z "$nf_version" ]]; then
            fail "Could not determine latest nerd-fonts release for 0xProto"
            return
        fi

        rm -f "$font_zip"
        rm -rf "$font_dir"
        mkdir -p "$font_dir"
        curl -fsSL -o "$font_zip" \
            "https://github.com/ryanoasis/nerd-fonts/releases/download/${nf_version}/0xProto.zip"
        unzip -qo "$font_zip" -d "$font_dir"
        fc-cache -f "$font_dir"
        rm -f "$font_zip"
        ok "0xProto Nerd Font installed (${nf_version})"
    fi
}

install_symbols_nerd_font() {
    local font_dir="$HOME/.local/share/fonts/NerdFontsSymbolsOnly"
    mkdir -p "$font_dir"
    if compgen -G "$font_dir/*.ttf" > /dev/null; then
        warn "Symbols Nerd Font already installed"
    else
        local nf_version
        nf_version=$(curl -s "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" | grep -Po '"tag_name": *"\K[^"]*')
        local font_zip="/tmp/NerdFontsSymbolsOnly.zip"

        if [[ -z "$nf_version" ]]; then
            fail "Could not determine latest nerd-fonts release for Symbols Nerd Font"
            return
        fi

        rm -f "$font_zip"
        rm -rf "$font_dir"
        mkdir -p "$font_dir"
        curl -fsSL -o "$font_zip" \
            "https://github.com/ryanoasis/nerd-fonts/releases/download/${nf_version}/NerdFontsSymbolsOnly.zip"
        unzip -qo "$font_zip" -d "$font_dir"
        fc-cache -f "$font_dir"
        rm -f "$font_zip"
        ok "Symbols Nerd Font installed (${nf_version})"
    fi
}

install_vimix_cursors() {
    local user_icons_dir="$HOME/.local/share/icons"
    local install_dir="/tmp/Vimix-cursors"
    if compgen -G "$user_icons_dir/Vimix-cursors*" > /dev/null; then
        warn "Vimix cursors already installed for user"
    else
        if ! command -v git &>/dev/null; then
            sudo apt-get install -y git
        fi
        rm -rf "$install_dir"
        git clone --depth 1 https://github.com/vinceliuice/Vimix-cursors.git "$install_dir"
        mkdir -p "$user_icons_dir"
        (cd "$install_dir" && ./install.sh)
        rm -rf "$install_dir"
        ok "Vimix cursors installed for user"
    fi

    # The upstream installer places themes in ~/.local/share/icons, but
    # libXcursor's default search path (no XCURSOR_PATH set) only checks
    # ~/.icons, /usr/share/icons and /usr/share/pixmaps — not the XDG data
    # dir. Without this symlink the theme is silently never found and
    # cursors fall back to the plain X core cursor.
    mkdir -p "$HOME/.icons"
    local theme_dir
    for theme_dir in "$user_icons_dir"/Vimix-cursors "$user_icons_dir"/Vimix-white-cursors; do
        [[ -d "$theme_dir" ]] || continue
        ln -sfn "$theme_dir" "$HOME/.icons/$(basename "$theme_dir")"
    done
    ok "Linked Vimix cursor themes into ~/.icons (libXcursor search path)"
}

install_graphite_gtk_theme() {
    local theme_dir="$HOME/.themes/Graphite-Dark"
    local install_dir="/tmp/Graphite-gtk-theme"
    if [[ -d "$theme_dir" ]]; then
        warn "Graphite GTK theme already installed"
    else
        rm -rf "$install_dir"
        git clone --depth 1 https://github.com/vinceliuice/Graphite-gtk-theme.git "$install_dir"
        (cd "$install_dir" && ./install.sh --color dark)
        rm -rf "$install_dir"
        ok "Graphite GTK theme installed"
    fi
}

install_tela_icon_theme() {
    local theme_dir="$HOME/.local/share/icons/Tela-dark"
    local install_dir="/tmp/Tela-icon-theme"
    if [[ -d "$theme_dir" ]]; then
        warn "Tela icon theme already installed"
    else
        rm -rf "$install_dir"
        git clone --depth 1 https://github.com/vinceliuice/Tela-icon-theme.git "$install_dir"
        (cd "$install_dir" && ./install.sh)
        rm -rf "$install_dir"
        ok "Tela icon theme installed"
    fi
}

install_rofi_theme() {
    local theme_dir="$HOME/.local/share/rofi/themes"
    local install_dir="/tmp/rofi-themes-collection"
    if [[ -f "$theme_dir/rounded-nord-dark.rasi" && -f "$theme_dir/template/rounded-template.rasi" ]]; then
        warn "Rounded Nord Rofi theme already installed"
    else
        rm -rf "$install_dir"
        git clone --depth 1 https://github.com/newmanls/rofi-themes-collection.git "$install_dir"
        mkdir -p "$theme_dir"
        mkdir -p "$theme_dir/template"
        install -m 644 "$install_dir/themes/rounded-nord-dark.rasi" "$theme_dir/"
        install -m 644 "$install_dir/themes/template/rounded-template.rasi" "$theme_dir/template/"
        rm -rf "$install_dir"
        ok "Rounded Nord Rofi theme installed"
    fi
}

detect_vimix_cursor_theme() {
    local dir theme
    for dir in "$HOME/.icons" "$HOME/.local/share/icons"; do
        [[ -d "$dir" ]] || continue
        if [[ -d "$dir/Vimix-white-cursors" ]]; then
            printf '%s\n' "Vimix-white-cursors"
            return 0
        fi
        theme=$(find "$dir" -maxdepth 1 -mindepth 1 -type d -name 'Vimix-cursors*' -printf '%f\n' | sort | sed -n '1p')
        if [[ -n "$theme" ]]; then
            printf '%s\n' "$theme"
            return 0
        fi
    done
    return 1
}

configure_kitty_defaults() {
    local app_dir="$HOME/.local/share/applications"
    local kitty_app_dir="$HOME/.local/kitty.app/share/applications"
    local kitty_icon="$HOME/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png"
    local kitty_bin="$HOME/.local/bin/kitty"
    local desktop

    if [[ -d "$kitty_app_dir" ]]; then
        mkdir -p "$app_dir"
        for desktop in kitty.desktop kitty-open.desktop; do
            [[ -f "$kitty_app_dir/$desktop" ]] || continue
            if [[ ! -f "$app_dir/$desktop" ]]; then
                cp "$kitty_app_dir/$desktop" "$app_dir/$desktop"
                sed -i "s|^Exec=kitty|Exec=$kitty_bin|g; s|^TryExec=kitty|TryExec=$kitty_bin|g" "$app_dir/$desktop"
                if [[ -f "$kitty_icon" ]]; then
                    sed -i "s|^Icon=kitty$|Icon=$kitty_icon|g" "$app_dir/$desktop"
                fi
                ok "Installed $desktop into $app_dir"
            fi
        done
        if command -v update-desktop-database &>/dev/null; then
            update-desktop-database "$app_dir" 2>/dev/null || true
        fi
    fi

    if [[ -x "$kitty_bin" ]] && command -v update-alternatives &>/dev/null; then
        local current_alt="" resolved_kitty=""
        current_alt="$(readlink -f /etc/alternatives/x-terminal-emulator 2>/dev/null || true)"
        resolved_kitty="$(readlink -f "$kitty_bin" 2>/dev/null || echo "$kitty_bin")"
        if [[ "$current_alt" != "$resolved_kitty" ]]; then
            sudo update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator "$kitty_bin" 50
            sudo update-alternatives --set x-terminal-emulator "$kitty_bin"
            ok "Configured x-terminal-emulator to kitty"
        else
            warn "x-terminal-emulator already set to kitty"
        fi
    fi
}

install_kitty() {
    if command -v kitty &>/dev/null; then
        warn "kitty already installed"
    else
        sudo apt-get install -y curl
        curl -fsSL https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin launch=n
        local kitty_bin="$HOME/.local/kitty.app/bin"
        mkdir -p "$HOME/.local/bin"
        ln -sf "$kitty_bin/kitty" "$HOME/.local/bin/kitty"
        ln -sf "$kitty_bin/kitten" "$HOME/.local/bin/kitten"
        ok "kitty installed"
    fi
    configure_kitty_defaults
}

link_i3_bin_scripts() {
    local i3_bin_dir="$HOME/.config/i3/bin"
    if [[ ! -d "$i3_bin_dir" ]]; then
        warn "i3 bin dir not found at $i3_bin_dir — skipping symlinks"
        return
    fi

    mkdir -p "$HOME/.local/bin"
    local script
    for script in "$i3_bin_dir"/*; do
        [[ -f "$script" ]] || continue
        ln -sf "$script" "$HOME/.local/bin/$(basename "$script")"
    done
    ok "Symlinked i3 bin scripts into ~/.local/bin"
}

configure_vimix_default_cursor() {
    local vimix_theme
    if ! vimix_theme="$(detect_vimix_cursor_theme)"; then
        warn "Could not find Vimix cursor theme — skipping default cursor config"
        return
    fi

    local default_theme_dir="$HOME/.icons/default"
    local default_theme_file="$default_theme_dir/index.theme"
    mkdir -p "$default_theme_dir"
    cat > "$default_theme_file" <<EOF
[Icon Theme]
Inherits=${vimix_theme}
EOF
    ok "Configured default cursor theme to ${vimix_theme}"
}

# ---------------------------------------------------------------------------
# Categories
# ---------------------------------------------------------------------------
CATEGORIES=(shell build-tools rust nvim git terminal docker desktop-x11 desktop-wayland)
LABELS=(
    "Shell              — zsh, antigen, CLI tools (eza, ripgrep, bat, fd, dust, starship, bottom, rm-improved, cpx), set as default shell"
    "Build tools        — C/C++ compiler toolchain and build/debug utilities"
    "Rust toolchain     — rustup, cargo, common native build dependencies"
    "Neovim             — build from source, tree-sitter-cli, fnm/Node, Mermaid CLI"
    "Git tools          — lazygit"
    "Terminal           — kitty, JetBrains Mono Nerd Font, 0xProto Nerd Font, Symbols Nerd Font"
    "Docker             — Docker Engine and Compose plugin"
    "Desktop (X11)      — i3, arandr, autorandr, betterlockscreen, picom, polybar, dunst, playerctl, bluetui, impala, Inter/Nerd Fonts, Vimix cursors"
    "Desktop (Hyprland) — hyprland, waybar, swaync, rofi, wlogout, hyprlock, hypridle, hyprpaper, grim/slurp, cliphist, brightnessctl, playerctl, nwg-displays, bluetui, impala, Inter/Nerd Fonts, themes"
)

# What proves a category is already on the machine: the binaries it provides,
# plus the artifacts whose presence the installers themselves check for. A
# leading / marks a path (globs allowed), anything else is a binary.
declare -A DETECT=(
    [shell]="zsh starship eza rg bat fd dust btm rip cpx $HOME/.zsh/antigen.zsh"
    [build-tools]="gcc clang cmake ninja meson gdb valgrind pkg-config"
    [rust]="rustup cargo"
    [nvim]="nvim tree-sitter fnm node npm mmdc"
    [git]="git lazygit"
    [terminal]="kitty $HOME/.local/share/applications/kitty.desktop $HOME/.local/share/fonts/JetBrainsMonoNerdFont $HOME/.local/share/fonts/0xProtoNerdFont/0xProtoNerdFont*.ttf $HOME/.local/share/fonts/NerdFontsSymbolsOnly/*.ttf"
    [docker]="docker"
    [desktop-x11]="i3 polybar dunst rofi picom feh flameshot playerctl arandr autorandr betterlockscreen i3lock bluetui impala /usr/share/fonts/opentype/inter/*.otf $HOME/.local/share/icons/Vimix-cursors* $HOME/.themes/Graphite-Dark $HOME/.local/share/icons/Tela-dark $HOME/.local/share/rofi/themes"
    [desktop-wayland]="hyprland waybar swaync rofi hyprlock hypridle hyprpaper grim slurp wl-copy cliphist brightnessctl playerctl wlogout nwg-displays kitty bluetui impala /usr/libexec/hyprpolkitagent /usr/share/fonts/opentype/inter/*.otf $HOME/.local/share/fonts/0xProtoNerdFont/0xProtoNerdFont*.ttf $HOME/.local/share/fonts/NerdFontsSymbolsOnly/*.ttf $HOME/.local/share/icons/Vimix-cursors* $HOME/.themes/Graphite-Dark $HOME/.local/share/icons/Tela-dark"
)

# cargo-binstall's bin dir is not necessarily on PATH yet in this session.
have() {
    local probe="$1"
    if [[ "$probe" == /* ]]; then
        compgen -G "$probe" >/dev/null
    elif command -v "$probe" &>/dev/null; then
        return 0
    else
        [[ -x "$BINSTALL_ROOT/bin/$probe" ]]
    fi
}

configured_login_shell() {
    local account login_shell
    if ! account="$(getent passwd "$(id -u)")"; then
        fail "Could not determine configured login shell from the account database" >&2
        return 1
    fi
    login_shell="${account##*:}"
    if [[ -z "$account" || "$login_shell" != /* ]]; then
        fail "Account database returned no valid configured login shell" >&2
        return 1
    fi
    printf '%s\n' "$login_shell"
}

declare -A DEP_PRESENT DEP_TOTAL
probe_installed() {
    local cat probe present total login_shell
    # Split on whitespace only: the path probes hold globs that `have` expands,
    # and letting the shell expand them here would inflate the totals.
    set -f
    for cat in "${CATEGORIES[@]}"; do
        present=0
        total=0
        for probe in ${DETECT[$cat]}; do
            total=$(( total + 1 ))
            if have "$probe"; then present=$(( present + 1 )); fi
        done
        if [[ "$cat" == shell ]]; then
            total=$(( total + 1 ))
            if login_shell="$(configured_login_shell)" && [[ "${login_shell##*/}" == zsh ]]; then
                present=$(( present + 1 ))
            fi
        fi
        DEP_PRESENT[$cat]=$present
        DEP_TOTAL[$cat]=$total
    done
    set +f
}

dep_state() {
    local cat="$1"
    if [[ ${DEP_PRESENT[$cat]:-0} -eq 0 ]]; then
        echo "none"
    elif [[ ${DEP_PRESENT[$cat]} -eq ${DEP_TOTAL[$cat]} ]]; then
        echo "all"
    else
        echo "some"
    fi
}

# Shown next to each category: is what it installs already on this machine?
dep_marker() {
    case "$(dep_state "$1")" in
        all)  echo "${GREEN}●${RESET}" ;;
        some) echo "${YELLOW}◐${RESET}" ;;
        *)    echo "${YELLOW}○${RESET}" ;;
    esac
}

dep_count() {
    local cat="$1"
    [[ "$(dep_state "$cat")" == "some" ]] && echo "  (${DEP_PRESENT[$cat]}/${DEP_TOTAL[$cat]})"
    return 0
}

dep_legend() {
    echo -e "  ${GREEN}●${RESET} installed   ${YELLOW}◐${RESET} partly installed   ${YELLOW}○${RESET} not found on this machine"
}

declare -A SELECTED
probe_installed

# Pre-tick rule: a category is on unless everything it installs is already
# present, so a re-run defaults to topping up whatever the machine is missing.
# An explicit flag still wins, `--all` included.
for cat in "${CATEGORIES[@]}"; do
    if [[ "$(dep_state "$cat")" == "all" ]]; then
        SELECTED[$cat]=0
    else
        SELECTED[$cat]=1
    fi
done

declare -A RESULTS

# ---------------------------------------------------------------------------
# Parse CLI flags
# ---------------------------------------------------------------------------
USE_FLAGS=false

usage() {
    echo "Usage: $(basename "$0") [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --all              Install everything"
    echo "  --shell            Zsh, antigen, CLI tools (eza, ripgrep, bat, fd, dust, starship, bottom, rm-improved, cpx)"
    echo "  --build-tools      C/C++ build toolchain and utilities"
    echo "  --rust             Rust toolchain (rustup, cargo)"
    echo "  --nvim             Neovim, tree-sitter-cli, fnm/Node, Mermaid CLI"
    echo "  --git              Lazygit"
    echo "  --terminal         Kitty terminal, JetBrains Mono Nerd Font, Symbols Nerd Font"
    echo "  --docker           Docker Engine and Compose plugin"
    echo "  --desktop-x11      i3, arandr, autorandr, betterlockscreen, polybar, dunst, playerctl, bluetui, impala, Inter/Nerd Fonts, Vimix cursors"
    echo "  --desktop-wayland  Hyprland, waybar, swaync, rofi, wlogout, hyprlock/idle/paper, grim/slurp, cliphist, brightnessctl, playerctl, nwg-displays, bluetui, impala, Inter/Nerd Fonts, themes"
    echo "  --help             Show this help message"
    echo ""
    echo "If no flags are given, an interactive menu is displayed, including"
    echo "when piped (curl | bash) — nothing is installed without selecting it."
}

if [[ $# -gt 0 ]]; then
    USE_FLAGS=true
    for cat in "${CATEGORIES[@]}"; do SELECTED[$cat]=0; done

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all)
                for cat in "${CATEGORIES[@]}"; do SELECTED[$cat]=1; done
                ;;
            --shell|--build-tools|--rust|--nvim|--git|--terminal|--docker|--desktop-x11|--desktop-wayland)
                SELECTED[${1#--}]=1
                ;;
            --help)
                usage
                exit 0
                ;;
            *)
                echo "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
        shift
    done
fi

# ---------------------------------------------------------------------------
# Interactive menu (when no flags and TTY is available)
# ---------------------------------------------------------------------------
# `[[ -r /dev/tty ]]` is not enough: with no controlling terminal the device
# node still passes an access() check but cannot be opened.
tty_available() {
    ( exec </dev/tty ) 2>/dev/null
}

show_menu() {
    local current="$1"
    local total="${#CATEGORIES[@]}"

    printf '\033[H\033[2J'
    echo ""
    info "Select categories to install:"
    echo ""
    for i in "${!CATEGORIES[@]}"; do
        local cat="${CATEGORIES[$i]}"
        local marker
        local cursor=" "
        if [[ ${SELECTED[$cat]} -eq 1 ]]; then
            marker="${GREEN}[x]${RESET}"
        else
            marker="[ ]"
        fi

        if [[ "$i" -eq "$current" ]]; then
            cursor="${BLUE}>${RESET}"
        fi

        echo -e " ${cursor} ${BOLD}$((i + 1))${RESET}) ${marker} $(dep_marker "$cat") ${LABELS[$i]}$(dep_count "$cat")"
    done
    echo ""
    dep_legend
    echo ""
    echo -e "  ${BOLD}↑/↓${RESET} Move    ${BOLD}Enter${RESET} Toggle    ${BOLD}q${RESET} Confirm    ${BOLD}a${RESET} Select all    ${BOLD}n${RESET} Select none"
    echo ""
}

interactive_menu() {
    if ! tty_available; then
        fail "No terminal available for the selection menu."
        echo "Pass categories explicitly, for example:"
        echo -e "  ${BOLD}--shell --nvim${RESET}   or   ${BOLD}--all${RESET}"
        exit 1
    fi

    local current=0
    local total="${#CATEGORIES[@]}"

    # An EXIT trap, not RETURN: the cursor must come back on Ctrl-C and on
    # any exit from inside the loop, not only when the menu returns.
    printf '\033[?25l'
    trap 'printf "\033[?25h"' EXIT

    while true; do
        show_menu "$current"
        local key
        if ! IFS= read -rsn1 key </dev/tty; then
            echo ""
            warn "Input closed — aborted, nothing installed."
            exit 0
        fi

        if [[ "$key" == $'\x1b' ]]; then
            IFS= read -rsn2 key </dev/tty || true
            key=$'\x1b'"$key"
        fi

        case "$key" in
            "")
                local cat="${CATEGORIES[$current]}"
                SELECTED[$cat]=$(( 1 - ${SELECTED[$cat]} ))
                ;;
            q|Q)
                break
                ;;
            a|A)
                for cat in "${CATEGORIES[@]}"; do SELECTED[$cat]=1; done
                ;;
            n|N)
                for cat in "${CATEGORIES[@]}"; do SELECTED[$cat]=0; done
                ;;
            $'\x1b[A')
                current=$(( (current - 1 + total) % total ))
                ;;
            $'\x1b[B')
                current=$(( (current + 1) % total ))
                ;;
            *)
                ;;
        esac
    done

    printf '\033[?25h'
    trap - EXIT
}

if [[ "$USE_FLAGS" == false ]]; then
    interactive_menu
fi

# ---------------------------------------------------------------------------
# Check at least one category selected
# ---------------------------------------------------------------------------
any_selected=false
for cat in "${CATEGORIES[@]}"; do
    if [[ ${SELECTED[$cat]} -eq 1 ]]; then
        any_selected=true
        break
    fi
done

if [[ "$any_selected" == false ]]; then
    warn "No categories selected. Nothing to do."
    exit 0
fi

# ---------------------------------------------------------------------------
# Pre-flight
# ---------------------------------------------------------------------------
info "Updating apt package lists..."
sudo apt-get update -qq

# ---------------------------------------------------------------------------
# Category: Shell
# ---------------------------------------------------------------------------
install_shell() {
    info "Installing shell tools..."

    sudo apt-get install -y zsh jq

    # antigen
    local antigen_dir="$HOME/.zsh"
    mkdir -p "$antigen_dir"
    if [[ ! -f "$antigen_dir/antigen.zsh" ]]; then
        curl -fsSL https://git.io/antigen > "$antigen_dir/antigen.zsh"
        ok "antigen installed"
    else
        warn "antigen already present"
    fi

    # CLI tools referenced by the zsh config
    if ! install_cargo_tools eza ripgrep bat fd-find du-dust starship bottom rm-improved cpx; then
        return 1
    fi

    # set zsh as default shell
    local login_shell zsh_path
    login_shell="$(configured_login_shell)" || return 1
    if [[ "${login_shell##*/}" != zsh ]]; then
        if ! zsh_path="$(command -v zsh)"; then
            fail "Could not find zsh to set as the default shell"
            return 1
        fi
        if ! (
            # PAM reads stdin, which is the script pipe under curl | bash.
            if [[ ! -t 0 ]] && tty_available; then
                exec </dev/tty || exit 1
            fi
            chsh -s "$zsh_path"
        ); then
            fail "Could not set default shell to zsh"
            return 1
        fi
        ok "Default shell set to zsh"
    else
        warn "zsh is already the default shell"
    fi

    ok "Shell tools installed"
}

# ---------------------------------------------------------------------------
# Category: Build tools
# ---------------------------------------------------------------------------
install_build_tools() {
    info "Installing C/C++ build tools..."

    sudo apt-get install -y \
        build-essential \
        pkg-config \
        cmake \
        ninja-build \
        meson \
        clang \
        lld \
        gdb \
        valgrind

    sudo apt-get install -y "linux-headers-$(uname -r)" 2>/dev/null || warn "Kernel headers for current kernel not available in apt"

    ok "Build tools installed"
}

# ---------------------------------------------------------------------------
# Category: Docker
# ---------------------------------------------------------------------------
install_docker() {
    info "Installing Docker..."

    sudo apt-get update
    sudo apt-get install -y ca-certificates curl gnupg
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg

    . /etc/os-release
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      ${VERSION_CODENAME} stable" | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    local docker_user="${SUDO_USER:-$USER}"
    if id -nG "$docker_user" | grep -qw docker; then
        warn "$docker_user is already in the docker group"
    else
        sudo usermod -aG docker "$docker_user"
        warn "Added $docker_user to the docker group; re-login is required"
    fi

    ok "Docker installed"
}

# ---------------------------------------------------------------------------
# Category: Rust toolchain
# ---------------------------------------------------------------------------
install_rust() {
    info "Installing Rust toolchain..."

    # Common native deps needed by many Rust crates
    sudo apt-get install -y build-essential pkg-config cmake libdbus-1-dev

    local cargo_env="${CARGO_HOME:-$HOME/.cargo}/env"
    # Detect an existing installation even when Cargo is not yet on PATH.
    # shellcheck disable=SC1090
    [[ -f "$cargo_env" ]] && source "$cargo_env"

    # Make rustup's destination visible before its installer checks PATH.
    export PATH="${CARGO_HOME:-$HOME/.cargo}/bin:$PATH"

    if ! command -v rustup &>/dev/null; then
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | bash -s -- -y --no-modify-path
    else
        warn "rustup already installed"
    fi

    # make cargo available in this session
    # shellcheck disable=SC1090
    [[ -f "$cargo_env" ]] && source "$cargo_env"

    ok "Rust toolchain installed"
}

# ---------------------------------------------------------------------------
# Category: Neovim
# ---------------------------------------------------------------------------
ensure_nvim_node() {
    export PATH="$HOME/.local/share/fnm:$PATH"
    if ! command -v fnm &>/dev/null; then
        sudo apt-get install -y curl unzip || return 1
        curl -fsSL https://fnm.vercel.app/install | bash || return 1
        ok "fnm installed"
    fi

    local fnm_env default_node
    fnm_env="$(fnm env --shell bash)" || return 1
    eval "$fnm_env"
    if default_node="$(fnm default)" && [[ -n "$default_node" ]]; then
        fnm use default || return 1
    else
        info "No default Node version; installing Node LTS"
        fnm install --lts --use || return 1
        default_node="$(fnm current)" || return 1
        fnm default "$default_node" || return 1
    fi

    if ! command -v node &>/dev/null || ! command -v npm &>/dev/null; then
        fail "Node/npm unavailable after activating fnm's default version"
        return 1
    fi
    if npm list -g --depth=0 @mermaid-js/mermaid-cli &>/dev/null; then
        already "Mermaid CLI installed for Node $default_node"
    else
        npm install -g @mermaid-js/mermaid-cli || return 1
        ok "Mermaid CLI installed for Node $default_node"
    fi
}

# The installed release tag, e.g. v0.12.4, or empty when nvim is absent. A
# nightly reports v0.13.0-dev-... and so never matches a release tag.
installed_nvim_version() {
    local banner=""
    command -v nvim &>/dev/null || return 0
    banner="$(nvim --version 2>/dev/null | head -1 || true)"
    [[ "$banner" == NVIM\ * ]] && echo "${banner#NVIM }"
    return 0
}

install_nvim() {
    ensure_nvim_node || return 1

    local fallback_version="v0.12.4"
    local latest_version=""
    if latest_version=$(curl -fsSL "https://api.github.com/repos/neovim/neovim/releases/latest" | grep -Po '"tag_name": *"\K[^"]*'); then
        :
    else
        warn "Could not fetch latest Neovim release tag, falling back to $fallback_version"
    fi

    local default_version="${latest_version:-$fallback_version}"
    local current_version
    current_version="$(installed_nvim_version)"

    # Already on the latest release: there is nothing to build.
    # Node/Mermaid dependencies were checked above.
    if [[ -n "$current_version" && "$current_version" == "$default_version" ]]; then
        already "Neovim $current_version is already the latest"
        if have tree-sitter; then
            warn "tree-sitter-cli already installed"
            return 0
        fi
        install_cargo_tools tree-sitter-cli || return 1
        return 0
    fi

    if [[ -n "$current_version" ]]; then
        info "Neovim $current_version installed, $default_version available"
    fi

    info "Installing Neovim from source..."

    local nvim_version
    nvim_version=$(prompt "Neovim version to build" "$default_version") || return 1

    # build dependencies
    sudo apt-get install -y ninja-build gettext cmake unzip curl build-essential fzf

    # clone and build
    local build_dir="/tmp/neovim-build"
    rm -rf "$build_dir"
    git clone --depth 1 --branch "$nvim_version" https://github.com/neovim/neovim "$build_dir"
    pushd "$build_dir" >/dev/null
    make -j "$(nproc)" CMAKE_BUILD_TYPE=RelWithDebInfo
    sudo make install
    popd >/dev/null
    rm -rf "$build_dir"

    ok "Neovim $nvim_version installed"

    # tree-sitter CLI: used by nvim-treesitter to build parsers
    install_cargo_tools tree-sitter-cli || return 1
}

# ---------------------------------------------------------------------------
# Category: Git tools
# ---------------------------------------------------------------------------
install_git() {
    info "Installing git tools..."

    sudo apt-get install -y git

    # lazygit
    local lazygit_version
    lazygit_version=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | grep -Po '"tag_name": *"v\K[^"]*')
    local lazygit_tar="/tmp/lazygit.tar.gz"
    curl -fsSL -o "$lazygit_tar" \
        "https://github.com/jesseduffield/lazygit/releases/download/v${lazygit_version}/lazygit_${lazygit_version}_Linux_x86_64.tar.gz"
    tar xf "$lazygit_tar" -C /tmp lazygit
    sudo install /tmp/lazygit -D -t /usr/local/bin/
    rm -f /tmp/lazygit "$lazygit_tar"

    ok "lazygit $lazygit_version installed"
}

# ---------------------------------------------------------------------------
# Category: Terminal
# ---------------------------------------------------------------------------
install_terminal() {
    info "Installing terminal tools..."

    sudo apt-get install -y unzip wget

    install_kitty

    # JetBrains Mono Nerd Font
    local font_dir="$HOME/.local/share/fonts/JetBrainsMonoNerdFont"
    if [[ ! -d "$font_dir" ]]; then
        local nf_version
        nf_version=$(curl -s "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" | grep -Po '"tag_name": *"\K[^"]*')
        local font_zip="/tmp/JetBrainsMono.zip"
        curl -fsSL -o "$font_zip" \
            "https://github.com/ryanoasis/nerd-fonts/releases/download/${nf_version}/JetBrainsMono.zip"
        mkdir -p "$font_dir"
        unzip -qo "$font_zip" -d "$font_dir"
        fc-cache -f "$font_dir"
        rm -f "$font_zip"
        ok "JetBrains Mono Nerd Font installed"
    else
        warn "JetBrains Mono Nerd Font already installed"
    fi

    install_0xproto_font
    install_symbols_nerd_font

    ok "Terminal tools installed"
}

# ---------------------------------------------------------------------------
# Category: Desktop (i3 / X11)
# ---------------------------------------------------------------------------
install_desktop_x11() {
    info "Installing X11 desktop tools..."

    sudo apt-get install -y i3 arandr autoconf autorandr dunst picom rofi feh flameshot playerctl fonts-inter wget unzip git build-essential cmake pkg-config libxcb1-dev libxcb-xkb-dev libxcb-image0-dev libxcb-util-dev libxcb-util0-dev libxcb-xinerama0-dev libxcb-randr0-dev libxcb-composite0-dev libxcb-xrm-dev libxkbcommon-dev libxkbcommon-x11-dev libxkbfile-dev libpam0g-dev libev-dev libcurl4-openssl-dev libjpeg-dev libpng-dev libgif-dev libcairo2-dev libfontconfig1-dev libx11-xcb-dev libxcb-cursor-dev
    sudo apt-get install -y sassc
    install_0xproto_font
    install_symbols_nerd_font
    install_vimix_cursors
    install_graphite_gtk_theme
    install_tela_icon_theme
    install_rofi_theme
    install_kitty
    configure_vimix_default_cursor
    link_i3_bin_scripts

    # i3lock-color / betterlockscreen
    # i3lock-color installs its binary as `i3lock`, and apt's i3 pulls in the
    # plain one, so the fork is identified by its copyright line, not the name.
    # Captured rather than piped: under pipefail a non-zero --version would
    # mask a match and rebuild a fork that is already there.
    local i3lock_banner=""
    i3lock_banner="$(i3lock --version 2>&1 || true)"
    if [[ "$i3lock_banner" != *"Raymond Li"* ]]; then
        local i3lock_color_dir="/tmp/i3lock-color"
        rm -rf "$i3lock_color_dir"
        git clone --depth 1 https://github.com/Raymo111/i3lock-color.git "$i3lock_color_dir"
        pushd "$i3lock_color_dir" >/dev/null
        ./install-i3lock-color.sh
        popd >/dev/null
        rm -rf "$i3lock_color_dir"
        ok "i3lock-color installed from source"
    else
        warn "i3lock-color already installed"
    fi

    if ! command -v betterlockscreen &>/dev/null; then
        wget https://raw.githubusercontent.com/betterlockscreen/betterlockscreen/main/install.sh -O - -q | bash -s user
        ok "betterlockscreen installed"
    else
        warn "betterlockscreen already installed"
    fi

    local betterlockscreen_wallpaper="$HOME/Pictures/wallpapers/1.jpg"
    local betterlockscreen_tmp=""
    if [[ ! -f "$betterlockscreen_wallpaper" ]]; then
        betterlockscreen_tmp="$(mktemp -d)"
        betterlockscreen_wallpaper="$betterlockscreen_tmp/1.jpg"
        if ! curl -fsSL \
            "https://raw.githubusercontent.com/kplieven/dotfiles/main/Pictures/wallpapers/1.jpg" \
            -o "$betterlockscreen_wallpaper"; then
            warn "Skipping betterlockscreen wallpaper generation (could not download tracked 1.jpg)"
            rm -rf "$betterlockscreen_tmp"
            betterlockscreen_tmp=""
        fi
    fi
    if [[ -z "${DISPLAY:-}" ]]; then
        warn "Skipping betterlockscreen wallpaper generation (DISPLAY is not set)"
    elif [[ -f "$betterlockscreen_wallpaper" ]]; then
        betterlockscreen -u "$betterlockscreen_wallpaper" --fx dimblur --dim 20 --blur 1.0
        ok "betterlockscreen dimblur cache generated from 1.jpg"
    fi
    [[ -n "$betterlockscreen_tmp" ]] && rm -rf "$betterlockscreen_tmp"

    # polybar
    sudo apt-get install -y polybar 2>/dev/null || warn "polybar not in apt, install manually"

    # Launched by the polybar network and bluetooth modules
    if ! install_cargo_tools bluetui impala; then
        return 1
    fi

    ok "X11 desktop tools installed"
}

# ---------------------------------------------------------------------------
# Category: Desktop (Hyprland / Wayland)
# ---------------------------------------------------------------------------
install_desktop_wayland() {
    info "Installing Hyprland / Wayland desktop tools..."

    if ! apt-cache show hyprland &>/dev/null; then
        fail "hyprland is not available in apt (requires Ubuntu 26.04+)"
        return 1
    fi

    sudo apt-get install -y \
        hyprland \
        xdg-desktop-portal-hyprland \
        hyprland-qtutils \
        waybar \
        sway-notification-center \
        rofi \
        hyprlock \
        hypridle \
        hyprpaper \
        hyprpolkitagent \
        grim \
        slurp \
        wl-clipboard \
        cliphist \
        brightnessctl \
        playerctl \
        wlogout \
        nwg-displays \
        fonts-inter \
        jq \
        python3 \
        libglib2.0-bin \
        libnotify-bin \
        gnome-keyring \
        wireplumber \
        bluez \
        sassc \
        curl \
        unzip \
        git

    install_0xproto_font
    install_symbols_nerd_font
    install_vimix_cursors
    install_graphite_gtk_theme
    install_tela_icon_theme
    install_kitty
    configure_vimix_default_cursor

    # brightnessctl needs video group membership without sudo
    local video_user="${SUDO_USER:-$USER}"
    if id -nG "$video_user" | grep -qw video; then
        warn "$video_user is already in the video group"
    else
        sudo usermod -aG video "$video_user"
        warn "Added $video_user to the video group; re-login is required for brightnessctl"
    fi

    # Launched by the waybar network and bluetooth modules
    if ! install_cargo_tools bluetui impala; then
        return 1
    fi

    ok "Hyprland / Wayland desktop tools installed"
}

# ---------------------------------------------------------------------------
# Run selected categories
# ---------------------------------------------------------------------------
INSTALL_FNS=(
    [0]=install_shell
    [1]=install_build_tools
    [2]=install_rust
    [3]=install_nvim
    [4]=install_git
    [5]=install_terminal
    [6]=install_docker
    [7]=install_desktop_x11
    [8]=install_desktop_wayland
)

echo ""
info "Starting installation..."
echo ""

for i in "${!CATEGORIES[@]}"; do
    cat="${CATEGORIES[$i]}"
    if [[ ${SELECTED[$cat]} -eq 1 ]]; then
        if ${INSTALL_FNS[$i]}; then
            RESULTS[$cat]="ok"
        else
            RESULTS[$cat]="fail"
        fi
    else
        RESULTS[$cat]="skip"
    fi
    echo ""
done

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
info "Installation summary:"
echo ""
for i in "${!CATEGORIES[@]}"; do
    cat="${CATEGORIES[$i]}"
    case "${RESULTS[$cat]}" in
        ok)   ok "${LABELS[$i]}" ;;
        fail) fail "${LABELS[$i]}" ;;
        skip)
            if [[ "$(dep_state "$cat")" == "all" ]]; then
                already "${LABELS[$i]}"
            else
                warn "${LABELS[$i]}"
            fi
            ;;
    esac
done
echo ""
info "Next step: run config-init.sh to deploy your dotfiles"
echo -e "  ${BOLD}curl -fsSL https://raw.githubusercontent.com/kplieven/dotfiles/master/scripts/config-init.sh | bash${RESET}"
echo ""
