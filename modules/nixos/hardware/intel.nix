{ pkgs, ... }:
{
	hardware.enableAllFirmware = true;
	hardware.enableRedistributableFirmware = true;

	systemd.tmpfiles.rules = [
		"w! /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost - - - - 1"
	];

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
