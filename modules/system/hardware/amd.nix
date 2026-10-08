{ pkgs, ... }:
{
	hardware.enableAllFirmware = true;
	hardware.graphics.extraPackages = with pkgs; [
		mesa
		libva
		libvdpau-va-gl
	];

	environment.sessionVariables = {
		LIBVA_DRIVER_NAME = "radeonsi";
		VDPAU_DRIVER = "radeonsi";
	};
}
