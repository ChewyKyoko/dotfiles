# Hardware configuration for RoundBox (AMD Desktop)
# TEMPLATE ONLY: not bootable until the UUID placeholders below are replaced.
# Generate with: sudo nixos-generate-config --show-hardware-config > /etc/nixos/hosts/RoundBox/hardware-configuration.nix
{ config, lib, pkgs, modulesPath, ... }:

{
  imports =
    [ (modulesPath + "/installer/scan/not-detected.nix")
    ];

  boot.initrd.availableKernelModules = [ "xhci_pci" "ahci" "nvme" "usb_storage" "sd_mod" ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-amd" ];
  boot.extraModulePackages = [ ];

  # You'll need to update these with your actual disk UUIDs
  fileSystems."/" =
    { device = "/dev/disk/by-uuid/YOUR-ROOT-UUID";
      fsType = "ext4";
    };

  fileSystems."/boot" =
    { device = "/dev/disk/by-uuid/YOUR-BOOT-UUID";
      fsType = "vfat";
      options = [ "fmask=0077" "dmask=0077" ];
    };

  swapDevices = [ ];

  # Warn (do not fail) while the placeholder UUIDs above are still in place,
  # so flake check stays green for Sakura but RoundBox is not mistaken for
  # bootable. A warning is printed on every RoundBox evaluation.
  warnings = lib.optional
    (config.fileSystems."/".device == "/dev/disk/by-uuid/YOUR-ROOT-UUID"
      || config.fileSystems."/boot".device == "/dev/disk/by-uuid/YOUR-BOOT-UUID")
    "RoundBox is a template: replace YOUR-ROOT-UUID and YOUR-BOOT-UUID in hosts/RoundBox/hardware-configuration.nix (see the generate command at the top of that file).";

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
