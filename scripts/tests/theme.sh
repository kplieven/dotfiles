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

mkdir -p \
    "$seed/scripts/themes" \
    "$seed/.config/waybar" \
    "$seed/.config/wlogout/icons" \
    "$seed/.config/hypr"

echo "# Dotfiles" > "$seed/README.md"
cp "$script_dir/config-init.sh" "$seed/scripts/config-init.sh"
cp "$script_dir/dependencies.sh" "$seed/scripts/dependencies.sh"
cp "$script_dir/theme.sh" "$seed/scripts/theme.sh"
cp "$script_dir/theme-render.py" "$seed/scripts/theme-render.py"
cp "$script_dir"/themes/*.json "$seed/scripts/themes/"

cat > "$seed/.config/waybar/config.jsonc.tmpl" <<'EOF'
{
  "clock": {
    "format": "<span color='{{accent}}'>·</span> <span color='{{fg}}'>%H:%M</span>"
  }
}
EOF
echo '<svg stroke="#cdd6f4"><rect/></svg>' > "$seed/.config/wlogout/icons/lock.svg"
echo "source = ~/.config/theme/current/hypr.conf" > "$seed/.config/hypr/hyprland.conf"

git -C "$seed" add -A
git -C "$seed" commit -q -m "seed"
git -C "$seed" push -q origin HEAD:master

mkdir -p "$home"

cfg() {
    HOME="$home" git --git-dir="$home/.dotfiles" --work-tree="$home" "$@"
}

# Case 1: Fresh checkout registers alias.theme and applies default tokyonight-moon
HOME="$home" DOTFILES_REPO_URL="$origin" bash "$script_dir/config-init.sh" --desktop-wayland >/dev/null

[[ "$(cfg config --get alias.theme)" == *"scripts/theme.sh"* ]] || {
    echo "FAIL: alias.theme not registered" >&2; exit 1;
}
[[ "$(cfg theme current)" == "tokyonight-moon" ]] || {
    echo "FAIL: expected default theme tokyonight-moon" >&2; exit 1;
}
for f in name mode palette.json hypr.conf hypr-batch.txt colors.css swaync.css rofi.rasi kitty.conf nvim \
         wlogout-icons/lock.svg wlogout-icons/lock-hover.svg; do
    [[ -f "$home/.config/theme/current/$f" ]] || { echo "FAIL: missing generated $f" >&2; exit 1; }
done
[[ "$(cat "$home/.config/theme/current/mode")" == "dark" ]] || {
    echo "FAIL: expected dark mode for tokyonight-moon" >&2; exit 1;
}
grep -q "#82aaff" "$home/.config/waybar/config.jsonc" || { echo "FAIL: waybar config missing tokyonight-moon accent" >&2; exit 1; }
if grep -q "{{" "$home/.config/waybar/config.jsonc"; then
    echo "FAIL: unexpanded template token in waybar config" >&2; exit 1
fi
grep -q 'stroke="#82aaff"' "$home/.config/theme/current/wlogout-icons/lock-hover.svg" || {
    echo "FAIL: lock-hover.svg not colored with tokyonight-moon blue" >&2; exit 1;
}
echo "PASS: fresh-checkout-default-theme"

# Case 2: Switching to catppuccin-mocha updates all generated artifacts and keeps config status clean
cfg theme --no-reload catppuccin-mocha >/dev/null
[[ "$(cfg theme current)" == "catppuccin-mocha" ]] || { echo "FAIL: current not updated" >&2; exit 1; }
grep -q "^catppuccin-mocha$" "$home/.config/theme/current/nvim" || { echo "FAIL: nvim theme not updated" >&2; exit 1; }
grep -q "rgb(89b4fa)" "$home/.config/theme/current/hypr.conf" || { echo "FAIL: hypr.conf not updated" >&2; exit 1; }
grep -q "rgb(89b4fa)" "$home/.config/theme/current/hypr-batch.txt" || { echo "FAIL: hypr-batch.txt not updated" >&2; exit 1; }
grep -q 'group:groupbar:col.active rgba(38436199) ; keyword group:groupbar:col.inactive rgba(11111b80)' "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: dark theme groupbar backgrounds missing" >&2; exit 1;
}
grep -q '^\$theme_groupbar_active = rgba(38436199)$' "$home/.config/theme/current/hypr.conf" || {
    echo "FAIL: dark theme groupbar background variable missing" >&2; exit 1;
}
grep -q "group:groupbar:text_color rgb(cdd6f4) ; keyword group:groupbar:text_color_inactive rgb(cdd6f4)" "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: dark theme groupbar titles do not match their backgrounds" >&2; exit 1;
}
grep -q "decoration:blur:brightness 0.85" "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: dark mode blur brightness missing" >&2; exit 1;
}
grep -q "@define-color theme_accent #89b4fa;" "$home/.config/theme/current/colors.css" || { echo "FAIL: colors.css not updated" >&2; exit 1; }
grep -q -- "--noti-bg: 36, 39, 58;" "$home/.config/theme/current/swaync.css" || { echo "FAIL: swaync.css not updated" >&2; exit 1; }
grep -q -- "--theme-surface-noti: #363a4f;" "$home/.config/theme/current/swaync.css" || { echo "FAIL: swaync.css card surface not opaque" >&2; exit 1; }
grep -q -- "--theme-surface-noti-hover: #494d64;" "$home/.config/theme/current/swaync.css" || { echo "FAIL: swaync.css card hover not opaque" >&2; exit 1; }
grep -q "accent:        #89b4fa;" "$home/.config/theme/current/rofi.rasi" || { echo "FAIL: rofi.rasi not updated" >&2; exit 1; }
grep -q "#89b4fa" "$home/.config/theme/current/kitty.conf" || { echo "FAIL: kitty.conf not updated" >&2; exit 1; }
grep -q "#89b4fa" "$home/.config/waybar/config.jsonc" || { echo "FAIL: waybar config not updated" >&2; exit 1; }
grep -q 'stroke="#89b4fa"' "$home/.config/theme/current/wlogout-icons/lock-hover.svg" || { echo "FAIL: lock-hover.svg not updated" >&2; exit 1; }
[[ -z "$(cfg status --porcelain)" ]] || { echo "FAIL: config status dirtied by theme switch" >&2; exit 1; }
echo "PASS: switch-to-catppuccin-clean-status"

# Case 3: Unknown theme fails and leaves active theme intact
if cfg theme --no-reload nonexistent-theme >/dev/null 2>&1; then
    echo "FAIL: unknown theme succeeded" >&2; exit 1
fi
[[ "$(cfg theme current)" == "catppuccin-mocha" ]] || { echo "FAIL: active theme mutated on error" >&2; exit 1; }
echo "PASS: unknown-theme-rejected"

# Case 4: Partial checkout without waybar/wlogout works cleanly
minimal_home="$tmp_dir/minimal"
mkdir -p "$minimal_home"
HOME="$minimal_home" bash "$script_dir/theme.sh" --no-reload tokyonight-night >/dev/null
[[ "$(HOME="$minimal_home" bash "$script_dir/theme.sh" current)" == "tokyonight-night" ]] || {
    echo "FAIL: minimal checkout theme current mismatch" >&2; exit 1;
}
[[ ! -e "$minimal_home/.config/waybar/config.jsonc" ]] || {
    echo "FAIL: waybar config generated when template absent" >&2; exit 1;
}
grep -q "^tokyonight-night$" "$minimal_home/.config/theme/current/nvim" || {
    echo "FAIL: minimal checkout nvim theme missing" >&2; exit 1;
}
echo "PASS: partial-checkout-without-desktop"

# Case 5: Light theme sets mode=light, readable on_accent, and higher frosted-glass opacity
cfg theme --no-reload tokyonight-day >/dev/null
[[ "$(cat "$home/.config/theme/current/mode")" == "light" ]] || {
    echo "FAIL: expected mode=light for tokyonight-day" >&2; exit 1;
}
grep -q "fg1:           #f5f6fa;" "$home/.config/theme/current/rofi.rasi" || {
    echo "FAIL: rofi fg1 missing light on_accent" >&2; exit 1;
}
grep -q "theme_bar_bg rgba(225, 226, 231, 0.55);" "$home/.config/theme/current/colors.css" || {
    echo "FAIL: colors.css missing light-mode glass alpha" >&2; exit 1;
}
grep -q "theme_tooltip_bg rgba(225, 226, 231, 0.88);" "$home/.config/theme/current/colors.css" || {
    echo "FAIL: colors.css missing light-mode tooltip opacity" >&2; exit 1;
}
grep -q -- "--noti-bg-alpha: 0.55;" "$home/.config/theme/current/swaync.css" || {
    echo "FAIL: swaync.css missing light-mode glass alpha" >&2; exit 1;
}
grep -q "decoration:blur:brightness 1.35" "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: light mode blur brightness missing" >&2; exit 1;
}
grep -q 'group:groupbar:col.active rgba(a0b3d399) ; keyword group:groupbar:col.inactive rgba(d0d5e380)' "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: light theme groupbar backgrounds missing" >&2; exit 1;
}
grep -q '^\$theme_groupbar_inactive = rgba(d0d5e380)$' "$home/.config/theme/current/hypr.conf" || {
    echo "FAIL: light theme groupbar background variable missing" >&2; exit 1;
}
grep -q "group:groupbar:text_color rgb(162447) ; keyword group:groupbar:text_color_inactive rgb(162447)" "$home/.config/theme/current/hypr-batch.txt" || {
    echo "FAIL: light theme groupbar titles do not match their backgrounds" >&2; exit 1;
}
grep -q "^tokyonight-day$" "$home/.config/theme/current/nvim" || {
    echo "FAIL: nvim theme not set to tokyonight-day" >&2; exit 1;
}
echo "PASS: light-theme-mode-and-contrast"
