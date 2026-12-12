{ pkgs, lib, ... }:
{
	services.irqbalance.enable = true;

	boot.kernel.sysctl = {
		"vm.swappiness" = 10;
		"vm.dirty_ratio" = 20;
		"vm.dirty_background_ratio" = 10;
		"vm.vfs_cache_pressure" = 100;
		"vm.dirty_writeback_centisecs" = 500;
		"vm.page-cluster" = 0;
		"vm.stat_interval" = 10;
		"kernel.sched_autogroup_enabled" = 1;
		"kernel.nmi_watchdog" = 0;
		# Omarchy: remove split-lock sleep penalties for games/Proton; x86 only.
		"kernel.split_lock_mitigate" = 0;
		"net.ipv4.tcp_fastopen" = 3;
		"net.core.netdev_max_backlog" = 16384;
		"net.ipv4.tcp_congestion_control" = "bbr";
		"net.ipv4.tcp_slow_start_after_idle" = 0;
		"net.ipv4.tcp_notsent_lowat" = 131072;
		"net.core.rmem_max" = 16777216;
		"net.core.wmem_max" = 16777216;
		"net.ipv4.tcp_wmem" = "4096 16384 16777216";
	};

	systemd.tmpfiles.rules = [
		"w! /sys/kernel/mm/transparent_hugepage/khugepaged/defrag - - - - 0"
		"f /var/lib/power-profiles-daemon/state.ini 0644 root root - [State]\\nbattery_aware=false\\n"
	];

	# Omarchy: kyber for interactive reads, 15ms NVMe APST cap.
	services.udev.extraRules = ''
		ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="nvme*|sd*|mmcblk*|vd*", ATTR{queue/scheduler}="kyber"
		ACTION=="add|change", SUBSYSTEM=="nvme", KERNEL=="nvme[0-9]*", TEST=="power/pm_qos_latency_tolerance_us", ATTR{power/pm_qos_latency_tolerance_us}=="100000", ATTR{power/pm_qos_latency_tolerance_us}="15000"
	'';

	systemd.services.power-profiles-daemon.preStart = lib.mkAfter ''
		${pkgs.gnused}/bin/sed -i 's/^battery_aware=.*/battery_aware=false/' /var/lib/power-profiles-daemon/state.ini 2>/dev/null || true
	'';
}
