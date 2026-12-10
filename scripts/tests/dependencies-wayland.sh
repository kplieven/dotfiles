#!/usr/bin/env bash
set -euo pipefail

script_dir="$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/..")"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

cat > "$tmp_dir/mocks.sh" <<'EOF'
trace() { printf '%s\n' "$*" >> "$TEST_LOG"; }

apt-cache() {
    trace "apt-cache $*"
    [[ "${TEST_HYPR_IN_APT:-yes}" == yes ]]
}

sudo() {
    trace "sudo $*"
    case "$*" in
        "apt-get update -qq") return 0 ;;
        "apt-get install -y "*) return 0 ;;
        "usermod -aG video "*) return 0 ;;
        "update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator "*) return 0 ;;
        "update-alternatives --set x-terminal-emulator "*) return 0 ;;
        *) echo "Unexpected sudo command: $*" >&2; return 1 ;;
    esac
}

id() {
    if [[ "$*" == "-u" ]]; then
        echo 1001
        return 0
    fi
    if [[ "$1" == "-nG" ]]; then
        if [[ "${TEST_IN_VIDEO:-no}" == yes ]]; then
            echo "testuser video"
        else
            echo "testuser sudo"
        fi
        return 0
    fi
    echo "Unexpected id invocation: $*" >&2
    return 1
}

getent() {
    printf 'testuser:x:1001:1001:Test User:%s:/usr/bin/zsh\n' "$HOME"
}

readlink() {
    if [[ "$*" == "-f /etc/alternatives/x-terminal-emulator" ]]; then
        printf '%s\n' "${TEST_ALT_TARGET:-/usr/bin/gnome-terminal.wrapper}"
        return 0
    fi
    command readlink "$@"
}

command() {
    if [[ "$#" -eq 2 && "$1" == -v ]]; then
        case "$2" in
            kitty|cargo-binstall|update-alternatives|update-desktop-database)
                printf '/usr/bin/%s\n' "$2"
                return 0
                ;;
            cargo) return 1 ;;
            *) return 1 ;;
        esac
    fi
    builtin command "$@"
}

update-desktop-database() { trace "update-desktop-database $*"; }
cargo-binstall() { trace "cargo-binstall $*"; }
curl() { echo "Unexpected curl: $*" >&2; return 1; }
git() { echo "Unexpected git: $*" >&2; return 1; }
EOF

setup_home() {
    local home="$1"
    rm -rf "$home"
    mkdir -p \
        "$home/.local/bin" \
        "$home/.local/kitty.app/share/applications" \
        "$home/.local/kitty.app/share/icons/hicolor/256x256/apps" \
        "$home/.local/share/fonts/0xProtoNerdFont" \
        "$home/.local/share/fonts/NerdFontsSymbolsOnly" \
        "$home/.local/share/icons/Vimix-cursors" \
        "$home/.local/share/icons/Vimix-white-cursors" \
        "$home/.local/share/icons/Tela-dark" \
        "$home/.themes/Graphite-Dark"
    touch \
        "$home/.local/share/fonts/0xProtoNerdFont/0xProtoNerdFont-Regular.ttf" \
        "$home/.local/share/fonts/NerdFontsSymbolsOnly/Symbols.ttf" \
        "$home/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png"
    cat > "$home/.local/bin/kitty" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$home/.local/bin/kitty"
    cat > "$home/.local/kitty.app/share/applications/kitty.desktop" <<'EOF'
[Desktop Entry]
Name=kitty
TryExec=kitty
Exec=kitty
Icon=kitty
EOF
}

fail_case() {
    cat "$output" "$log" >&2
    echo "FAIL: $case_name: $*" >&2
    exit 1
}

# Case 1: Fresh Ubuntu 26.04+ install of --desktop-wayland
case_name="wayland-fresh-install"
home="$tmp_dir/home1"
output="$tmp_dir/out1"
log="$tmp_dir/log1"
setup_home "$home"
: > "$log"

HOME="$home" USER=testuser PATH=/usr/bin:/bin BASH_ENV="$tmp_dir/mocks.sh" \
    TEST_LOG="$log" TEST_HYPR_IN_APT=yes TEST_IN_VIDEO=no \
    bash "$script_dir/dependencies.sh" --desktop-wayland >"$output" 2>&1 \
    || fail_case "installer exited non-zero"

grep -Fq 'Unexpected ' "$output" && fail_case "unexpected command invoked"
grep -Fq '[FAIL]' "$output" && fail_case "unexpected category failure"
grep -Eq '^sudo apt-get install -y .*hyprland .*waybar .*sway-notification-center .*rofi .*hyprlock .*hypridle .*hyprpaper .*hyprpolkitagent .*wlogout .*nwg-displays .*fonts-inter' "$log" \
    || fail_case "missing expected Hyprland apt packages"
if grep -Eq '^sudo apt-get install -y .*(sway |kanshi)' "$log"; then
    fail_case "legacy sway/kanshi package still installed"
fi
grep -Fxq 'sudo usermod -aG video testuser' "$log" \
    || fail_case "user was not added to video group"
grep -Fxq "sudo update-alternatives --set x-terminal-emulator $home/.local/bin/kitty" "$log" \
    || fail_case "x-terminal-emulator was not configured to kitty"
grep -Fq "Exec=$home/.local/bin/kitty" "$home/.local/share/applications/kitty.desktop" \
    || fail_case "kitty.desktop was not installed with absolute kitty path"
grep -Fxq 'Inherits=Vimix-white-cursors' "$home/.icons/default/index.theme" \
    || fail_case "default Vimix cursor theme was not configured"
grep -Eq '^cargo-binstall .* bluetui$' "$log" || fail_case "bluetui was not installed"
grep -Eq '^cargo-binstall .* impala$' "$log" || fail_case "impala was not installed"
echo "PASS: $case_name"

# Case 2: Already in video group and x-terminal-emulator already set to kitty
case_name="wayland-idempotent-video-and-alt"
home="$tmp_dir/home2"
output="$tmp_dir/out2"
log="$tmp_dir/log2"
setup_home "$home"
: > "$log"

HOME="$home" USER=testuser PATH=/usr/bin:/bin BASH_ENV="$tmp_dir/mocks.sh" \
    TEST_LOG="$log" TEST_HYPR_IN_APT=yes TEST_IN_VIDEO=yes \
    TEST_ALT_TARGET="$home/.local/bin/kitty" \
    bash "$script_dir/dependencies.sh" --desktop-wayland >"$output" 2>&1 \
    || fail_case "installer exited non-zero"

if grep -q '^sudo usermod ' "$log"; then
    fail_case "usermod ran even though user was already in video group"
fi
if grep -q '^sudo update-alternatives ' "$log"; then
    fail_case "update-alternatives ran even though kitty was already default"
fi
echo "PASS: $case_name"

# Case 3: hyprland missing from apt (e.g. Ubuntu 24.04) fails cleanly
case_name="wayland-missing-from-apt"
home="$tmp_dir/home3"
output="$tmp_dir/out3"
log="$tmp_dir/log3"
setup_home "$home"
: > "$log"

HOME="$home" USER=testuser PATH=/usr/bin:/bin BASH_ENV="$tmp_dir/mocks.sh" \
    TEST_LOG="$log" TEST_HYPR_IN_APT=no \
    bash "$script_dir/dependencies.sh" --desktop-wayland >"$output" 2>&1 \
    || fail_case "wrapper exited unexpectedly"

grep -Fq 'requires Ubuntu 26.04+' "$output" \
    || fail_case "missing Ubuntu 26.04+ guidance when hyprland is unavailable"
grep -Fq '[FAIL]  Desktop (Hyprland)' "$output" \
    || fail_case "desktop-wayland failure was not reported in summary"
if grep -q '^sudo apt-get install ' "$log"; then
    fail_case "apt-get install ran despite hyprland missing from apt"
fi
echo "PASS: $case_name"
