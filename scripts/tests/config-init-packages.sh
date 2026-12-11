#!/usr/bin/env bash
set -euo pipefail

script_dir="$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/..")"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

origin="$tmp_dir/origin.git"
seed="$tmp_dir/seed"
home="$tmp_dir/home"

git init --bare -q "$origin"
git clone -q "$origin" "$seed"
git -C "$seed" config user.email test@example.com
git -C "$seed" config user.name Test

# Seed representative files for each relevant package and shared desktop paths
mkdir -p \
    "$seed/scripts" \
    "$seed/.config/gtk-3.0" \
    "$seed/.config/gtk-4.0" \
    "$seed/.config/rofi" \
    "$seed/.local/share/rofi/themes" \
    "$seed/Pictures/wallpapers" \
    "$seed/.config/i3" \
    "$seed/.config/hypr" \
    "$seed/.config/waybar" \
    "$seed/.config/swaync" \
    "$seed/.config/wlogout/icons" \
    "$seed/.config/systemd/user/dunst.service.d" \
    "$seed/.config/kitty" \
    "$seed/.config/environment.d" \
    "$seed/.config/nvim" \
    "$seed/.local/share/applications"

echo "# Dotfiles" > "$seed/README.md"
cp "$script_dir/config-init.sh" "$seed/scripts/config-init.sh"
cp "$script_dir/dependencies.sh" "$seed/scripts/dependencies.sh"
cat > "$seed/scripts/install-waybar.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOME/waybar-install.log"
exit "${TEST_WAYBAR_STATUS:-0}"
EOF
echo "gtk3" > "$seed/.config/gtk-3.0/settings.ini"
echo "gtk4" > "$seed/.config/gtk-4.0/settings.ini"
echo "rofi" > "$seed/.config/rofi/config.rasi"
echo "theme" > "$seed/.local/share/rofi/themes/midnight-glass.rasi"
echo "wall" > "$seed/Pictures/wallpapers/1.jpg"
echo "i3" > "$seed/.config/i3/config"
echo "hypr" > "$seed/.config/hypr/hyprland.conf"
echo "waybar" > "$seed/.config/waybar/config.jsonc"
echo "swaync" > "$seed/.config/swaync/config.json"
echo "wlogout" > "$seed/.config/wlogout/layout"
echo "svg" > "$seed/.config/wlogout/icons/lock.svg"
echo "[Unit]" > "$seed/.config/systemd/user/dunst.service.d/x11-only.conf"
echo "kitty" > "$seed/.config/kitty/kitty.conf"
echo "kitty.desktop" > "$seed/.config/xdg-terminals.list"
echo "kitty.desktop" > "$seed/.config/GNOME-xdg-terminals.list"
echo "kitty.desktop" > "$seed/.config/ubuntu-xdg-terminals.list"
echo 'PATH=${HOME}/.local/bin:${PATH}' > "$seed/.config/environment.d/999-defaults.conf"
echo "[General]" > "$seed/.config/kdeglobals"
echo "nvim" > "$seed/.config/nvim/init.lua"
echo "[Desktop Entry]" > "$seed/.local/share/applications/nvim.desktop"

git -C "$seed" add -A
git -C "$seed" commit -q -m "seed"
git -C "$seed" push -q origin HEAD:master

mkdir -p "$home"

# Case 1: Fresh checkout of desktop-wayland includes Hyprland + shared desktop files, not X11
HOME="$home" DOTFILES_REPO_URL="$origin" bash "$script_dir/config-init.sh" --desktop-wayland >/dev/null

for f in \
    .config/hypr/hyprland.conf \
    .config/waybar/config.jsonc \
    .config/swaync/config.json \
    .config/wlogout/layout \
    .config/wlogout/icons/lock.svg \
    .config/systemd/user/dunst.service.d/x11-only.conf \
    .config/gtk-3.0/settings.ini \
    .config/gtk-4.0/settings.ini \
    .config/rofi/config.rasi \
    .local/share/rofi/themes/midnight-glass.rasi \
    Pictures/wallpapers/1.jpg; do
    [[ -f "$home/$f" ]] || { echo "FAIL: missing $f after --desktop-wayland" >&2; exit 1; }
done
[[ ! -e "$home/.config/i3/config" ]] || { echo "FAIL: i3 checked out with --desktop-wayland" >&2; exit 1; }
[[ "$(cat "$home/waybar-install.log")" == "--if-needed --jobs 2" ]] || {
    echo "FAIL: fresh Wayland checkout did not invoke the bounded Waybar installer" >&2; exit 1;
}
echo "PASS: desktop-wayland-checkout"

# Case 2: Adding terminal + nvim checks out default terminal files and nvim.desktop
HOME="$home" bash "$script_dir/config-init.sh" add terminal nvim >/dev/null
for f in \
    .config/kitty/kitty.conf \
    .config/xdg-terminals.list \
    .config/GNOME-xdg-terminals.list \
    .config/ubuntu-xdg-terminals.list \
    .config/environment.d/999-defaults.conf \
    .config/kdeglobals \
    .config/nvim/init.lua \
    .local/share/applications/nvim.desktop; do
    [[ -f "$home/$f" ]] || { echo "FAIL: missing $f after add terminal nvim" >&2; exit 1; }
done
echo "PASS: terminal-and-nvim-add"

# Case 3: Adding then removing desktop-x11 preserves shared Rofi/GTK/wallpapers while desktop-wayland stays active
HOME="$home" bash "$script_dir/config-init.sh" add desktop-x11 >/dev/null
[[ -f "$home/.config/i3/config" ]] || { echo "FAIL: i3 missing after add desktop-x11" >&2; exit 1; }

HOME="$home" bash "$script_dir/config-init.sh" --yes remove desktop-x11 >/dev/null
[[ ! -e "$home/.config/i3/config" ]] || { echo "FAIL: i3 not removed" >&2; exit 1; }
for f in .config/rofi/config.rasi .local/share/rofi/themes/midnight-glass.rasi Pictures/wallpapers/1.jpg .config/gtk-3.0/settings.ini; do
    [[ -f "$home/$f" ]] || { echo "FAIL: shared $f was dropped while desktop-wayland remained active" >&2; exit 1; }
done
echo "PASS: shared-desktop-preserved"

# Case 4: Removing the last desktop package refuses when a shared desktop file has uncommitted edits
echo "dirty" >> "$home/.config/rofi/config.rasi"
if HOME="$home" bash "$script_dir/config-init.sh" --yes remove desktop-wayland >/dev/null 2>&1; then
    echo "FAIL: removal succeeded despite uncommitted edit in shared rofi config" >&2
    exit 1
fi
[[ -f "$home/.config/rofi/config.rasi" ]] || { echo "FAIL: dirty shared file was deleted" >&2; exit 1; }
echo "PASS: dirty-shared-desktop-guarded"

# Case 5: Non-Wayland setups skip Waybar; adding Wayland installs it afterwards.
other_home="$tmp_dir/other-home"
mkdir -p "$other_home"
HOME="$other_home" DOTFILES_REPO_URL="$origin" bash "$script_dir/config-init.sh" --nvim >/dev/null
[[ ! -e "$other_home/waybar-install.log" ]] || {
    echo "FAIL: non-Wayland checkout installed Waybar" >&2; exit 1;
}
HOME="$other_home" bash "$script_dir/config-init.sh" add desktop-wayland >/dev/null
[[ "$(cat "$other_home/waybar-install.log")" == "--if-needed --jobs 2" ]] || {
    echo "FAIL: adding Wayland did not invoke the Waybar installer" >&2; exit 1;
}
echo "PASS: waybar-only-for-selected-wayland"

# Case 6: Installation failures must not be reported as a successful setup.
failed_home="$tmp_dir/failed-home"
mkdir -p "$failed_home"
if HOME="$failed_home" DOTFILES_REPO_URL="$origin" TEST_WAYBAR_STATUS=1 \
    bash "$script_dir/config-init.sh" --desktop-wayland >"$tmp_dir/failed-output" 2>&1; then
    echo "FAIL: Wayland setup ignored a Waybar installation failure" >&2
    exit 1
fi
[[ -f "$failed_home/waybar-install.log" ]] || {
    echo "FAIL: setup failed before invoking the Waybar installer" >&2; exit 1;
}
echo "PASS: waybar-install-failure-propagated"
