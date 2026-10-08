{
	imports = [
		./hardware-configuration.nix
		../../modules/system/base.nix
		../../modules/system/network.nix
		../../modules/system/services.nix
		../../modules/system/desktop.nix
		../../modules/system/sddm.nix
		../../modules/system/performance.nix
		../../modules/system/hardware/amd.nix
	];

	networking.hostName = "RoundBox";

	zramSwap.memoryPercent = 25;

	boot.kernel.sysctl = {
		"kernel.sched_latency_ns" = 1000000;
	};
}
