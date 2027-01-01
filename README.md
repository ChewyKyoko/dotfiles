# Kyoko's NixOS configuration

![Desktop preview](docs/preview.png)

NixOS flake for two x86_64 systems. Sakura is a Lenovo ThinkPad T14 Gen 5
with an Intel Meteor Lake processor. RoundBox is an AMD desktop template with
placeholder disk UUIDs.

## Hosts

- **Sakura** - Lenovo ThinkPad T14 Gen 5 (Intel), with MangoWM, Quickshell,
  Zen Browser, and laptop-specific power and hardware settings.
- **RoundBox** - AMD desktop template. Replace the UUIDs in
  `hosts/RoundBox/hardware-configuration.nix` before installing it.

## Repository layout

- `hosts/` - machine-specific NixOS, hardware, and Home Manager settings
- `modules/nixos/` - shared system services and desktop configuration
- `modules/home/` - shared user applications and desktop settings
- `dotfiles/` - Quickshell, Zen, Equibop, lock screen, and wallpaper files
- `pkgs/` and `overlays/` - local packages and package adjustments
- `docs/` - architecture notes and Windows VM setup

See [the architecture guide](docs/architecture.md) for details on how the
desktop configuration fits together. The [Windows VM guide](docs/windows-vm.md)
covers the VM configured on Sakura.

## Apply configuration

On Sakura:

```bash
sudo nixos-rebuild switch --flake /etc/nixos#Sakura
```

Before applying a change, run the flake check and build the Sakura system:

```bash
nix flake check --no-build --no-write-lock-file
nix build --no-link .#nixosConfigurations.Sakura.config.system.build.toplevel
```

## Credits

The desktop shell UI is inspired by
[Octashell](https://github.com/octagonemusic/octashell). The monochrome palette
and Zen site styles are based on [pwnbox](https://pwnbox.skuntir.com) by
Kernelstub (Prepakis Georgios) and Walless Al Essa.
