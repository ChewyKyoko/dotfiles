{ pkgs, ... }:
{
	hardware.enableAllFirmware = true;
	hardware.enableRedistributableFirmware = true;

	systemd.tmpfiles.rules = [
		"w! /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost - - - - 1"
	];

	# Cap sustained package power (PL1): bursts keep the short-term limit,
	# long loads settle at 35W instead of the stock 57W.
	systemd.services.rapl-power-limit = {
		description = "Cap Intel RAPL PL1 at 35W";
		wantedBy = [ "multi-user.target" ];
		unitConfig.ConditionPathExists = "/sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw";
		serviceConfig.Type = "oneshot";
		script = "echo 35000000 > /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw";
	};

	hardware.graphics.enable = true;
	hardware.graphics.extraPackages = with pkgs; [
		intel-media-driver
		vpl-gpu-rt
		intel-compute-runtime
	];

	environment.systemPackages = with pkgs; [
		level-zero
	];

	environment.sessionVariables = {
		LIBVA_DRIVER_NAME = "iHD";
		LD_LIBRARY_PATH = "/run/opengl-driver/lib";
		MESA_SHADER_CACHE_MAX_SIZE = "4G";
	};
}
