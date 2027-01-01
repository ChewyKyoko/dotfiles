{ lib, pkgs, ... }:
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
	];

	networking.hostName = "Sakura";

	# Lenovo ThinkPad T14 Gen 5 (Intel, Meteor Lake).
	hardware.enableAllFirmware = true;
	hardware.enableRedistributableFirmware = true;
	hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
	hardware.graphics.enable = true;
	hardware.graphics.extraPackages = with pkgs; [
		intel-media-driver
		vpl-gpu-rt
		intel-compute-runtime
	];

	environment.systemPackages = with pkgs; [ level-zero ];
	environment.sessionVariables = {
		LIBVA_DRIVER_NAME = "iHD";
		LD_LIBRARY_PATH = "/run/opengl-driver/lib";
		MESA_SHADER_CACHE_MAX_SIZE = "4G";
	};

	systemd.tmpfiles.rules = [
		"w! /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost - - - - 1"
		"z /sys/class/powercap/intel-rapl:0/energy_uj 0440 root wheel - -"
		"z /sys/class/powercap/intel-rapl:0:0/energy_uj 0440 root wheel - -"
		"z /sys/class/powercap/intel-rapl:1/energy_uj 0440 root wheel - -"
		"z /sys/class/powercap/intel-rapl-mmio:0/energy_uj 0440 root wheel - -"
	];

	systemd.services.rapl-power-limit = {
		description = "Cap Intel RAPL PL1 at 35W";
		wantedBy = [ "multi-user.target" ];
		unitConfig.ConditionPathExists = "/sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw";
		serviceConfig.Type = "oneshot";
		script = "echo 35000000 > /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw";
	};

	zramSwap.memoryPercent = 100;
	# Allow more parallel Nix builds on this 14-thread CPU (base.nix caps at 2x2).
	nix.settings = {
		max-jobs = lib.mkForce 4;
		cores = lib.mkForce 4;
	};
	boot.kernel.sysctl."vm.swappiness" = lib.mkForce 150;

	powerManagement.enable = true;

	# Single power writer (TLP sysfs); no power-profiles-daemon API consumers.
	services.power-profiles-daemon.enable = false;
	services.tlp = {
		enable = true;
		pd.enable = false;
		settings = {
			PLATFORM_PROFILE_ON_AC = "performance";
			PLATFORM_PROFILE_ON_BAT = "low-power";
			CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
			CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
			CPU_BOOST_ON_AC = 1;
			CPU_BOOST_ON_BAT = 0;
			MAX_LOST_WORK_SECS_ON_AC = 0;
			MAX_LOST_WORK_SECS_ON_BAT = 0;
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
	# thermald 2.5.11 exits on Meteor Lake (CPU model 6:aa:4, DYTC lapmode).
	services.thermald.enable = false;

	services.scx = {
		enable = true;
		scheduler = "scx_bpfland";
	};

	programs.nix-ld.enable = true;

	services.logind.settings = {
		Login.HandleLidSwitch = "suspend";
		Login.HandleLidSwitchExternalPower = "lock";
		Login.HandleLidSwitchDocked = "ignore";
	};

	systemd.services.set-charge-thresholds = {
		description = "Cap ThinkPad charge thresholds at 75-80%";
		wantedBy = [ "multi-user.target" ];
		unitConfig.ConditionPathExists = "/sys/class/power_supply/BAT0";
		script = ''
			echo 75 > /sys/class/power_supply/BAT0/charge_start_threshold
			echo 80 > /sys/class/power_supply/BAT0/charge_stop_threshold
		'';
		serviceConfig.Type = "oneshot";
	};

	systemd.services.apply-dmic-gain = {
		description = "Enable ThinkPad DMIC capture path, DRC and beamformer";
		unitConfig.ConditionPathExists = "/proc/asound/card0";
		path = [ pkgs.alsa-utils ];
		script = ''
			amixer -c0 cset name='Dmic0 Capture Switch' on
			amixer -c0 cset name='Dmic0 Capture DRC switch' on
			amixer -c0 cset name='Dmic0 Capture TDFB beam switch' on
		'';
		serviceConfig.Type = "oneshot";
	};

	# Start the DMIC setup after the SOF sound card appears.
	services.udev.extraRules = ''
		ACTION=="add", SUBSYSTEM=="sound", KERNEL=="card0", TAG+="systemd", ENV{SYSTEMD_WANTS}+="apply-dmic-gain.service"
	'';

	boot.kernelParams = [
		"nmi_watchdog=0"               # ~0.5W - disable hardware watchdog
		"snd_hda_intel.power_save=10"  # audio codec autosuspend after 10s idle; 0 caused glitches, 1 was clicky
		"acpi.ec_no_wakeup=1"          # ~0.1W - prevent EC spurious wakeups (ThinkPad)
		"usbcore.autosuspend=5"        # USB devices autosuspend after 5s idle
		"bluetooth.disable_ertm=1"
		"i915.force_probe=!7d45"
		"xe.force_probe=7d45"
	];
}
