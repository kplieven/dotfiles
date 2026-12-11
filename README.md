# Dotfiles setup

```zsh
curl -fsSL https://raw.githubusercontent.com/kplieven/dotfiles/master/scripts/dependencies.sh | bash
curl -fsSL https://raw.githubusercontent.com/kplieven/dotfiles/master/scripts/config-init.sh | bash
```

Both scripts open an interactive menu — including when piped through `bash`, so nothing is installed without being selected. Pass flags (`--shell --nvim`, or `--all`) to skip the menu.

Run `dependencies.sh` first if you want the machine prerequisites installed for you. It is intended for Ubuntu/Debian and can install shell, Rust, Neovim, Git, terminal, and desktop packages. Once the dotfiles are checked out it is also reachable as `config dependencies`, with the same menu and flags.

Its menu marks what is already on the machine — ● installed, ◐ partly installed, ○ not found — and pre-ticks only the categories that are missing something, so a re-run tops up the gaps instead of reinstalling everything. Explicit flags are unaffected: `--all` still installs all of it. Neovim is compared by version rather than by presence: selecting it when the installed release is already the latest skips the source build. Otherwise, the installer prompts for a release tag, defaulting to the detected latest release when you press Enter. The prompt remains visible when the script is piped through `bash`. Without an available terminal, it reports that it is using the default and continues without waiting for input. If release detection fails, the installer warns and uses its bundled fallback version as the default.

Shell completeness also requires zsh as the account's configured login shell, even when all shell tools are installed. The installer checks the account database rather than the current session's `$SHELL`, so shell setup is pre-selected when needed without selecting a desktop, and reruns avoid unnecessary `chsh` calls. When piped through `bash`, `chsh` reads its password from the terminal rather than the script pipe.

`config-init.sh` then:

1. Clones the bare repo into `~/.dotfiles` if it is missing.
2. Checks out **only the selected packages** into your home directory, via git sparse-checkout.
3. Moves any conflicting files into `~/.dotfiles-backup/` and retries the checkout.
4. Disables untracked-file noise in the dotfiles repo.
5. For `desktop-wayland`, installs the fixed Waybar 0.16.0 and GTK layer-shell 0.10.1 privately under `~/.local`, building with at most two jobs. Missing build dependencies are installed through apt; reruns skip the build when the private installation is already present.

The menu comes pre-selected: on a first run from the dependencies detected on the machine (`nvim` installed, so the Neovim package is ticked), and afterwards from whatever is already checked out.

## Packages

| Package | Contents |
| --- | --- |
| `shell` | `.zshrc`, `.zsh/`, starship |
| `nvim` | `.config/nvim/`, `.config/mermaid/`, `nvim.desktop` |
| `git` | `.gitconfig`, `.gitconfig-barco`, lazygit |
| `terminal` | kitty, default terminal config (`xdg-terminals.list`, `environment.d`, `kdeglobals`) |
| `desktop-x11` | i3, polybar, dunst, picom, betterlockscreen |
| `desktop-wayland` | hyprland, waybar, swaync, wlogout, dunst X11-only override |
| `copilot` | `.copilot/` |
| `agents` | `.agents/`, `.github/` |

`README.md` and `scripts/` are always checked out. GTK settings, Rofi (`midnight-glass` theme), and wallpapers follow whichever desktop package is selected. The `desktop-wayland` dependency installer targets Ubuntu 26.04+ (where `hyprland` is packaged in apt).

Change the selection at any time:

```zsh
config packages                 # menu, pre-ticked with what is checked out
config packages list            # what is selected, and how many files each has
config packages add nvim        # check a package out
config packages remove nvim     # remove it from $HOME
```

Removing a package deletes its files from `$HOME` but keeps them in the repo, where they go on receiving updates — so re-adding it later brings back the current version. A package with uncommitted changes is refused rather than left half-removed.

`config pull` and `config push` need no special handling: pulls update unselected files inside the repo without writing them to `$HOME`, and commits only ever see the packages you have checked out.

## Themes

Color palettes live in `scripts/themes/*.json` (default: `tokyonight-moon`, with dark and light presets including `tokyonight-day` and `catppuccin-latte`). Switch themes across Hyprland, Hyprlock, Waybar, SwayNC, wlogout, Rofi, Kitty, Neovim, and your system light/dark appearance (`gsettings` / `xdg-desktop-portal` `color-scheme`, GTK theme, and icons) at once:

```zsh
config theme                      # interactive picker
config theme list                 # list palettes and active theme
config theme tokyonight-moon      # apply dark theme and live-reload running apps
config theme tokyonight-day       # apply light theme and switch PC to light mode
config theme apply                # re-render recorded theme (run automatically by config packages)
```

Generated color files are written untracked to `~/.config/theme/current/` (and `~/.config/waybar/config.jsonc` is rendered from `~/.config/waybar/config.jsonc.tmpl`), so switching themes never dirties `config status`. Each palette declares `"mode": "dark" | "light"` to drive system appearance and frosted-glass contrast. To add a new theme, drop another JSON file into `scripts/themes/`.

## Mermaid in Neovim

`config dependencies --nvim` activates fnm's default Node version (installing
Node LTS when no default exists) and installs `@mermaid-js/mermaid-cli` using
that version's npm. These dependencies are checked even when Neovim needs no
source rebuild. Global npm packages belong to each Node version; rerun the
command after changing fnm's default version.

The Neovim package includes `.config/mermaid/bin/mmdc`, a wrapper used only on
Neovim's PATH. It passes `.config/mermaid/puppeteer.json` to the real CLI for
linting and inline rendering. Launch Neovim with fnm-managed Node on PATH.
The CLI installation downloads Puppeteer's browser; Linux browser runtime
libraries must also be available. Kitty supports inline graphics on Neovim
0.12+, while chafa is an optional fallback. Browser preview does not need mmdc.

The Mermaid config overrides the inline generator's default output to PNG,
because upstream hands SVG directly to Kitty's raster-only image decoder.
It reuses the plugin's generator and cleanup; explicit output paths, linting,
and browser preview are unchanged.

The Puppeteer config disables Chromium's sandbox to work on hosts where
sandboxed launches fail. Use it only where needed and avoid untrusted diagrams.

## What gets loaded

`~/.zshrc` sources the files in `~/.zsh/` in this order:

1. `completion.zsh`
2. `env.zsh`
3. `antigen.zsh`
4. `plugins.zsh`
5. `prompt.zsh`
6. `aliases.zsh`

That means your shell setup, PATH changes, plugin loading, prompt, and aliases are split into small, focused files.
