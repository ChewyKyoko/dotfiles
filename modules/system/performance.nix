{ ... }:
{
	services.irqbalance.enable = true;
	powerManagement.cpuFreqGovernor = "performance";

	boot.kernel.sysctl = {
		"vm.swappiness" = 100;
		"vm.dirty_ratio" = 20;
		"vm.dirty_background_ratio" = 10;
		"vm.vfs_cache_pressure" = 100;
		"vm.dirty_writeback_centisecs" = 500;
		"vm.page-cluster" = 0;
		"kernel.sched_autogroup_enabled" = 1;
		"kernel.nmi_watchdog" = 0;
		"net.ipv4.tcp_fastopen" = 3;
		"net.core.netdev_max_backlog" = 16384;
		"net.ipv4.tcp_congestion_control" = "bbr";
	};
}
