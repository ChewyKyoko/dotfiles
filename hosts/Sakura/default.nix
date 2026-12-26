{ lib, ... }:
{
	imports = [
		./hardware-configuration.nix
		../../modules/nixos/base.nix
		../../modules/nixos/network.nix
		../../modules/nixos/services.nix
		../../modules/nixos/desktop.nix
		../../modules/nixos/ly.nix
		../../modules/nixos/performance.nix
		../../modules/nixos/virtualisation.nix
		../../modules/nixos/hardware/intel.nix
		../../modules/nixos/hardware/thinkpad.nix
		../../modules/nixos/intel-lpmd.nix
	];

	networking.hostName = "Sakura";

	zramSwap.memoryPercent = 100;
	boot.kernel.sysctl."vm.swappiness" = lib.mkForce 100;

	powerManagement.enable = true;

	services.intel-lpmd = {
		enable = true;
		configFile = ./intel_lpmd.xml;
	};

	services.scx = {
		enable = true;
		scheduler = "scx_bpfland";
	};

	programs.nix-ld.enable = true;

	boot.kernelParams = [
		"nmi_watchdog=0"               # ~0.5W - disable hardware watchdog
		"iwlwifi.power_save=1"         # ~0.2W - Wi-Fi power save
		"snd_hda_intel.power_save=10"  # audio codec autosuspend after 10s idle; 0 caused glitches, 1 was clicky
		"acpi.ec_no_wakeup=1"          # ~0.1W - prevent EC spurious wakeups (ThinkPad)
		"usbcore.autosuspend=5"        # USB devices autosuspend after 5s idle
		"bluetooth.disable_ertm=1"
		"i915.force_probe=!7d45"
		"xe.force_probe=7d45"
	];
}
