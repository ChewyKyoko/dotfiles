# Kyoko NixOS

![preview](docs/preview.png)

NixOS flake configuration with MangoWM and Quickshell.

See [docs/architecture.md](docs/architecture.md) for the repository layout.
Windows 11 VM setup is in [docs/windows-vm.md](docs/windows-vm.md).

## Apps

* **WM:** MangoWM (Wayland compositor, static wallpaper, monochrome palette)
* **Shell:** Quickshell (Octashell-style bar, launcher, clipboard, control panel)
* **Terminal:** foot
* **Browser:** Zen (static monochrome CSS; site styles served locally for the pwnbox-styles extension)
* **Chat:** Equibop (Discord client, static monochrome QuickCSS via Home Manager)
* **Editor:** Helix
* **AI:** OpenCode
* **Screenshots:** msnap (grim + slurp + satty + wayfreeze)
* **System monitor:** btop
* **Power:** power-profiles-daemon (`performance` for games)
* **Audio:** pwvucontrol
* **Bluetooth:** blueman
* **File manager:** Flea
* **Media:** mpv
* **Minecraft:** Prism Launcher
* **Screen recording:** GPU Screen Recorder
* **Clipboard:** cliphist (systemd service)
* **Lock screen:** swaylock-effects

## Hosts

* **Sakura:** current Intel laptop
* **RoundBox:** template for a future AMD desktop; not bootable until the UUID placeholders in `hosts/RoundBox/hardware-configuration.nix` are replaced

## Rebuild

```bash
nix flake check --no-build --no-write-lock-file
sudo nixos-rebuild switch --flake /etc/nixos#Sakura
```

## Credits

Desktop shell UI heavily inspired by [Octashell](https://github.com/octagonemusic/octashell).

Monochrome palette and Zen site styles come from [pwnbox](https://pwnbox.skuntir.com) by Kernelstub (Prepakis Georgios) and Walless Al Essa; Zen and Equibop CSS is baked into this repo.
