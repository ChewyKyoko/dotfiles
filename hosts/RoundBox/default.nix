{
	imports = [
		./hardware-configuration.nix
		../../modules/nixos/base.nix
		../../modules/nixos/network.nix
		../../modules/nixos/services.nix
		../../modules/nixos/desktop.nix
		../../modules/nixos/ly.nix
		../../modules/nixos/performance.nix
		../../modules/nixos/hardware/amd.nix
	];

	networking.hostName = "RoundBox";

	services.power-profiles-daemon.enable = true;

	zramSwap.memoryPercent = 25;
}
