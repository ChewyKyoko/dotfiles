{ pkgs, ... }:
{
	# CLI only (talks to tlp-pd over D-Bus); the PPD service itself stays off.
	environment.systemPackages = [ pkgs.power-profiles-daemon ];

	networking.modemmanager.enable = false;

	services = {
		upower.enable = true;
		usbmuxd.enable = false;
		logrotate.enable = false;
		# TLP replaces PPD (asserted mutually exclusive upstream); services.tlp.pd
		# keeps the PowerProfiles D-Bus API for DE profile switchers.
		# Revert path: power-profiles-daemon.enable = true, tlp.enable = false.
		power-profiles-daemon.enable = false;
		tlp = {
			enable = true;
			pd.enable = true;
			settings = {
				PLATFORM_PROFILE_ON_AC = "balanced";
				PLATFORM_PROFILE_ON_BAT = "low-power";
				CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
				CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
				CPU_BOOST_ON_AC = 1;
				CPU_BOOST_ON_BAT = 0;
				PCIE_ASPM_ON_AC = "default";
				PCIE_ASPM_ON_BAT = "powersupersave";
				RUNTIME_PM_ON_AC = "on";
				RUNTIME_PM_ON_BAT = "auto";
				USB_AUTOSUSPEND = 1;
				WIFI_PWR_ON_AC = "off";
				WIFI_PWR_ON_BAT = "on";
				SOUND_POWER_SAVE_ON_BAT = 1;
			};
		};
		# thermald 2.5.11 exits on this machine: unsupported CPU model 6:aa:4
		# (Meteor Lake) and DYTC lapmode present. ThinkPad EC + platform_profile govern thermals here.
		thermald.enable = false;
		gvfs.enable = true;
		gnome.gnome-keyring.enable = true;
		pipewire = {
			enable = true;
			alsa.enable = true;
			alsa.support32Bit = true;
			pulse.enable = true;
			wireplumber.enable = true;
			extraConfig.pipewire."92-low-latency" = {
				"context.properties" = {
					"default.clock.rate" = 48000;
					"default.clock.quantum" = 512;
					"default.clock.min-quantum" = 256;
					"default.clock.max-quantum" = 2048;
				};
			};
		};
		fwupd.enable = true;
		libinput.enable = true;
	};
}
