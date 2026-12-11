#!/usr/bin/env bash
set -euo pipefail

script_dir="$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/..")"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

for args in '--jobs 0' '--jobs -1' '--jobs nope' '--jobs' '--unknown'; do
    read -r -a options <<< "$args"
    if bash "$script_dir/install-waybar.sh" "${options[@]}" >"$tmp_dir/output" 2>&1; then
        echo "FAIL: accepted invalid arguments: $args" >&2
        exit 1
    fi
done
echo "PASS: invalid-build-options"

home="$tmp_dir/home"
prefix="$home/.local/opt/waybar-0.16.0-gtk-layer-shell-0.10.1"
mkdir -p "$prefix/bin" "$prefix/lib"
cat > "$prefix/bin/waybar" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$LD_LIBRARY_PATH"
printf '<%s>\n' "$@"
EOF
chmod +x "$prefix/bin/waybar"
touch "$prefix/lib/libgtk-layer-shell.so.0"
output="$(HOME="$home" LD_LIBRARY_PATH=/existing bash "$script_dir/waybar.sh" --config "path with spaces")"
[[ "$output" == "$prefix/lib:/existing"$'\n<--config>\n<path with spaces>' ]] || {
    echo "FAIL: private library or arguments were not preserved" >&2
    exit 1
}
echo "PASS: private-library-and-arguments"

output="$(env -u LD_LIBRARY_PATH HOME="$home" bash "$script_dir/waybar.sh" --version)"
[[ "$output" == "$prefix/lib"$'\n<--version>' ]] || {
    echo "FAIL: launcher requires an existing LD_LIBRARY_PATH" >&2
    exit 1
}
echo "PASS: unset-library-path"

cache="$tmp_dir/cache"
for component in gtk-layer-shell waybar; do
    if [[ "$component" == waybar ]]; then
        rev="$(sed -n 's/^WAYBAR_REV=//p' "$script_dir/install-waybar.sh")"
    else
        rev="$(sed -n 's/^LAYER_SHELL_REV=//p' "$script_dir/install-waybar.sh")"
    fi
    mkdir -p "$cache/dotfiles/waybar/$component-$rev"
    touch "$cache/dotfiles/waybar/$component-$rev/meson.build"
done
cat > "$tmp_dir/mocks.sh" <<'EOF'
pkg-config() { return 0; }
meson() { return 0; }
sudo() { echo "Unexpected dependency installation" >&2; return 1; }
curl() { echo "Unexpected source download" >&2; return 1; }
EOF
(
    cd "$script_dir/.." >/dev/null
    HOME="$home" XDG_CACHE_HOME="$cache" CDPATH=. BASH_ENV="$tmp_dir/mocks.sh" \
        bash scripts/install-waybar.sh --jobs 2 >"$tmp_dir/install-output"
)
[[ "$(readlink -f "$home/.local/bin/waybar")" == "$script_dir/waybar.sh" ]] || {
    echo "FAIL: CDPATH corrupted the installed launcher path" >&2
    exit 1
}
echo "PASS: installation-with-cdpath"

rm "$home/.local/bin/waybar"
cat > "$tmp_dir/no-build.sh" <<'EOF'
pkg-config() { echo "Unexpected dependency check" >&2; return 1; }
meson() { echo "Unexpected rebuild" >&2; return 1; }
sudo() { echo "Unexpected dependency installation" >&2; return 1; }
curl() { echo "Unexpected source download" >&2; return 1; }
EOF
HOME="$home" XDG_CACHE_HOME="$cache" BASH_ENV="$tmp_dir/no-build.sh" \
    bash "$script_dir/install-waybar.sh" --if-needed --jobs 2 >"$tmp_dir/install-output"
[[ "$(readlink -f "$home/.local/bin/waybar")" == "$script_dir/waybar.sh" ]] || {
    echo "FAIL: skipped build did not restore the launcher" >&2
    exit 1
}
echo "PASS: installed-build-skipped-and-launcher-restored"

rm "$home/.local/bin/waybar"
printf 'user launcher\n' > "$home/.local/bin/waybar"
if HOME="$home" XDG_CACHE_HOME="$cache" BASH_ENV="$tmp_dir/mocks.sh" \
    bash "$script_dir/install-waybar.sh" >"$tmp_dir/install-output" 2>&1; then
    echo "FAIL: installer replaced an existing user launcher" >&2
    exit 1
fi
[[ "$(cat "$home/.local/bin/waybar")" == "user launcher" ]] || {
    echo "FAIL: existing user launcher was modified" >&2
    exit 1
}
echo "PASS: preserving-existing-launcher"

rm "$prefix/lib/libgtk-layer-shell.so.0"
output="$(HOME="$home" bash "$script_dir/waybar.sh" --version)"
[[ "$output" == "$(/usr/bin/waybar --version)" ]] || {
    echo "FAIL: incomplete private installation did not fall back to system Waybar" >&2
    exit 1
}
echo "PASS: safe-fallback-before-installation"
