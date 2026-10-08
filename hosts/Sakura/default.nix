{
	imports = [
		./hardware-configuration.nix
		../../modules/system/base.nix
		../../modules/system/network.nix
		../../modules/system/services.nix
		../../modules/system/desktop.nix
		../../modules/system/sddm.nix
		../../modules/system/performance.nix
		../../modules/system/hardware/intel.nix
		../../modules/system/hardware/thinkpad.nix
	];

	networking.hostName = "Sakura";

	powerManagement.enable = true;

	services.thermald.enable = true;

	xdg.portal.wlr.settings.screencast = {
		chooser_type = "none";
		output_name = "eDP-1";
	};

	# Meteor Lake power-saver kernel parameters
	# Reference: https://blog.fsck.com/agent-blog/2026/03/30/linux-power-tuning-meteor-lake/
	boot.kernelParams = [
		"nmi_watchdog=0"               # ~0.5W - disable hardware watchdog
		"i915.enable_psr=2"            # ~0.3W - Panel Self Refresh (idle display)
		"i915.enable_fbc=1"            # ~0.1W - framebuffer compression
		"i915.enable_dc=4"             # ~0.1W - deep display power states
		"iwlwifi.power_save=1"         # ~0.2W - Wi-Fi power save
		"snd_hda_intel.power_save=0"   # audio codec - disabled, was causing mic/audio glitches
		"acpi.ec_no_wakeup=1"          # ~0.1W - prevent EC spurious wakeups (ThinkPad)
		"usbcore.autosuspend=5"        # USB devices autosuspend after 5s idle
	];
}
