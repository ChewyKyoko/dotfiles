# Architecture

## Repository layout

```
.
├── flake.nix                 # inputs, overlays, host definitions
├── hosts/                    # per-machine NixOS + home-manager configs
│   ├── Sakura/
│   └── RoundBox/
├── modules/
│   ├── nixos/                # system modules
│   │   ├── base.nix
│   │   ├── desktop.nix       # Mango and UWSM session setup
│   │   ├── network.nix
│   │   ├── ly.nix            # Ly display manager
│   │   ├── security.nix
│   │   ├── services.nix
│   │   ├── virtualisation.nix # libvirt + Windows VM host setup
│   │   ├── performance.nix   # shared sysctl/tmpfiles/udev tuning
│   │   └── hardware/
│   │       └── amd.nix       # RoundBox (AMD) graphics/firmware
│   └── home/                 # home-manager modules
│       ├── default.nix
│       ├── idle.nix          # swayidle, swaywardlock, DPMS, suspend
│       ├── mango.nix         # Mango keybinds and settings
│       ├── zen-browser.nix   # Zen wrapper + hardening (pwnbox prefs)
│       ├── shared.nix        # shared packages and Quickshell wiring
│       └── …
├── overlays/
│   └── default.nix           # local nixpkgs overlay
├── pkgs/                     # local packages (swaywardlock)
├── dotfiles/
│   ├── config/quickshell/    # Quickshell QML, scripts, theme data
│   ├── config/equibop/       # static monochrome QuickCSS
│   ├── zen/                  # static Zen CSS, pwnbox site styles, extension
│   └── wallpapers/
└── docs/
```

Sakura is a Lenovo ThinkPad T14 Gen 5 with an Intel Meteor Lake processor.
Its hardware and power settings live in `hosts/Sakura/default.nix`; shared
performance tuning lives in `modules/nixos/performance.nix`. The AMD hardware
profile for the future RoundBox
desktop lives in `modules/nixos/hardware/amd.nix`.

## How files are deployed

Home Manager links `dotfiles/config/quickshell` read-only into
`~/.config/quickshell` through:

```nix
programs.quickshell.configs.quickshell = ../../dotfiles/config/quickshell;
```

Wallpaper state is written under `~/.cache/quickshell/` instead of into the
linked config. Colors and app CSS are static in the repo.

The wallpaper is a repository asset at
`dotfiles/wallpapers/wallpaper.jpg`. Stylix reads it directly, and Mango's
autostart seeds the Quickshell wallpaper state from it on first login.

Lock screen is `swaywardlock` (blur + clock over the wallpaper); Ly is the
display manager (Wayland-only) and does not use themes.

## Quickshell layout

`dotfiles/config/quickshell/` is the shell root:

| Path | Role |
| --- | --- |
| `shell.qml` | ShellRoot, wallpaper, bar, popups, utilities |
| `bar/` | Top bar, modules, and Wi-Fi/Bluetooth settings panel |
| `popups/` | Volume, brightness, notifications |
| `utilities/` | Launcher, clipboard, emoji, wallpaper |
| `services/` | Notification server and time source |
| `theme/` | Static monochrome palette and layout constants |
| `scripts/` | Runtime helper scripts |

## Theme flow

- Stylix is build-time only: `dotfiles/base16-monochrome.yaml` and
  `dotfiles/wallpapers/wallpaper.jpg` feed static assets. There is no runtime
  color daemon; `scripts/monochromize-theme-css.py` is an offline dev helper
  that regenerates the Zen/Equibop CSS and is not deployed at runtime. The wallpaper selector only
  changes the image through `swaybg`.
- Quickshell reads a fixed monochrome palette from
  `dotfiles/config/quickshell/theme/`.
- Zen loads static CSS from `dotfiles/zen/zen-userChrome.css` and
  `dotfiles/zen/zen-userContent.css` through `userChrome`/`userContent` imports
  set by Home Manager. Site styles from `dotfiles/zen/userstyles/` are served
  by Caddy on `127.0.0.1:8311`; the `pwnbox-styles` extension in
  `dotfiles/zen/extension/` injects them live.
- Equibop gets `dotfiles/config/equibop/quickCss.css` via an XDG config symlink.
  Edit that file in the repo; the in-app QuickCSS editor cannot save over the link.
- Selecting a wallpaper runs `scripts/set-theme`, which only writes
  `~/.cache/quickshell/current-wallpaper` and `wallpaper-state.json`.
  `shell.qml` watches the JSON file and updates `Theme.wallpaper`; Mango's
  autostart restores the last choice at login.

## Power management

Sakura uses TLP as the single power writer (`hosts/Sakura/default.nix`):
`services.tlp.pd.enable = false` and the standalone
power-profiles-daemon service is disabled, so nothing else writes EPP or
platform profile. The custom `intel-lpmd` module was removed: its XML
disabled the HFI/WLT power and proxy features (thread placement stayed with lpmd), and TLP is the single power writer. RoundBox uses the
native power-profiles-daemon service.

## Logging tradeoff

`modules/nixos/base.nix` uses persistent journald storage, capped at 512M,
with an additional 64M runtime journal cap. Logs survive reboots, subject to
the configured size and free-space limits. `modules/nixos/security.nix`
disables coredumps.

## Session behavior

- `modules/home/idle.nix` runs `swayidle`:
  - 5 min: lock with swaywardlock
  - 10 min: output power off, restored on activity
  - 20 min: suspend
  - before sleep: lock with swaywardlock, after resume: output on

## Flake outputs

| Output | Purpose |
| --- | --- |
| `nixosConfigurations.Sakura` | Current Intel laptop |
| `nixosConfigurations.RoundBox` | AMD desktop template |
| `overlays.default` | Local packages, the GPU recorder rpath fix, and the yt-dlp JS runtime override (yt-dlp comes in via mpv-with-scripts) |
| `checks.x86_64-linux.scripts` | shellcheck, bash syntax, and JS syntax checks for shell scripts and the Zen extension |

## Validation

```bash
nix flake check --no-build --no-write-lock-file
nix build --no-link .#nixosConfigurations.Sakura.config.system.build.toplevel
```
