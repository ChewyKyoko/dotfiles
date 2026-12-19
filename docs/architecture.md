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
│   │   ├── hardware/
│   │   ├── base.nix
│   │   ├── desktop.nix       # Mango, ly, swaylock, UWSM setup
│   │   ├── network.nix
│   │   ├── performance.nix
│   │   ├── ly.nix
│   │   ├── security.nix
│   │   └── services.nix
│   └── home/                 # home-manager modules
│       ├── default.nix
│       ├── idle.nix          # swayidle lock/DPMS/suspend
│       ├── mango.nix         # Mango keybinds and settings
│       ├── zen-browser.nix   # Zen wrapper + hardening (pwnbox prefs)
│       ├── shared.nix        # shared packages and Quickshell wiring
│       └── …
├── overlays/
│   └── default.nix           # local nixpkgs overlay
├── pkgs/                     # local packages (intel-lpmd)
├── dotfiles/
│   ├── config/quickshell/    # Quickshell QML, scripts, theme data
│   ├── config/equibop/       # static monochrome QuickCSS
│   ├── zen/                  # static Zen CSS, pwnbox site styles, extension
│   └── wallpapers/
└── docs/
```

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

Lock screen is `swaylock-effects` (blur + clock over the wallpaper); Ly is the
display manager (Wayland-only) and does not use themes.

## Quickshell layout

`dotfiles/config/quickshell/` is the shell root:

| Path | Role |
| --- | --- |
| `shell.qml` | ShellRoot, wallpaper, bar, popups, utilities |
| `bar/` | Top bar and its modules |
| `popups/` | Volume, brightness, notifications |
| `utilities/` | Launcher, clipboard, emoji, wallpaper, control panel |
| `services/` | Notification server and time source |
| `theme/` | Static monochrome palette and layout constants |
| `scripts/` | Runtime helper scripts |

## Theme flow

- Stylix is build-time only: `dotfiles/base16-monochrome.yaml` and
  `dotfiles/wallpapers/wallpaper.jpg` feed static assets. There is no runtime
  color daemon and no Python theming script. The wallpaper selector only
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

`services.power-profiles-daemon.enable = true` in `modules/nixos/services.nix`
exposes the standard PPD API to the bar widget and `powerprofilesctl`. Sakura
also runs `intel-lpmd` (MTL WLT proxy, `hosts/Sakura/intel_lpmd.xml`); PPD owns
EPP in practice. `battery_aware=false` (seeded in
`modules/nixos/performance.nix`) keeps `balanced` at `balance_performance` on
battery. Wrap games in `game-performance %command%` for the `performance`
profile during play.

## Logging tradeoff

`modules/nixos/base.nix` mounts `/var/log` as a 64M tmpfs and sets journald
to `volatile` storage capped at 64M. `modules/nixos/security.nix` disables
coredumps. Logs therefore do not survive a reboot: a boot failure or kernel
panic cannot be debugged from the previous boot's journal. This is a chosen
tradeoff for fewer disk writes; switch `services.journald.storage` to
`persistent` if post-crash evidence is ever needed.

## Session behavior

- `modules/home/idle.nix` runs `swayidle`:
  - 5 min: lock with swaylock-effects
  - 10 min: output power off, restored on activity
  - 20 min: suspend
  - before sleep: lock with swaylock-effects, after resume: output on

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
