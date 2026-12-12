{ lib, ... }:
# Kernel + system hardening (NixOS wiki: NixOS_Hardening)
# Baselines removed in 26.05 (profiles.hardened, linux_hardened) - hand-rolled subset.
# Trimmed for a smooth-running desktop: no oops=panic, no page_poison,
# io_uring left enabled (Proton/Steam), perf/ptrace usable for dev.
{
	security.protectKernelImage = true;
	security.apparmor.enable = true;

	# Core dumps can contain secrets. No swap means no hibernation anyway.
	systemd.coredump.enable = false;
	boot.kernel.sysctl."kernel.core_pattern" = "/dev/null";

	boot.kernelParams = [
		"slab_nomerge"
		"page_alloc.shuffle=1"
		"randomize_kstack_offset=on"
		"vsyscall=none"
	];

	boot.blacklistedKernelModules = [
		"ax25"
		"netrom"
		"rose"
		"dccp"
		"sctp"
		"rds"
		"tipc"
		"decnet"
		"econet"
		"ipx"
		"appletalk"
		"adfs"
		"affs"
		"bfs"
		"befs"
		"cramfs"
		"efs"
		"erofs"
		"exofs"
		"freevxfs"
		"minix"
		"nilfs2"
		"qnx4"
		"qnx6"
		"sysv"
		"ufs"
		"hfs"
		"hfsplus"
		"hpfs"
		"udf"
		"jffs2"
		"firewire_core"
		"firewire_ohci"
		"atm"
		"p8022"
		"psnap"
		"x25"
		"n_hdlc"
		"vivid"
		"floppy"
		"pcspkr"
		"snd_pcsp"
	];

	boot.kernel.sysctl = {
		"kernel.kptr_restrict" = "2";
		"kernel.dmesg_restrict" = 1;
		"kernel.unprivileged_bpf_disabled" = 2;
		"kernel.yama.ptrace_scope" = 1;
		"kernel.randomize_va_space" = 2;
		"vm.mmap_rnd_bits" = 32;
		"vm.mmap_rnd_compat_bits" = 16;
		"vm.mmap_min_addr" = 65536;
		"fs.protected_symlinks" = 1;
		"fs.protected_hardlinks" = 1;
		"fs.protected_fifos" = 2;
		"fs.protected_regular" = 2;
		"fs.suid_dumpable" = 0;
		"vm.unprivileged_userfaultfd" = 0;
		"dev.tty.ldisc_autoload" = 0;

		"net.core.bpf_jit_harden" = 2;
		"net.core.bpf_jit_kallsyms" = 0;
		"net.ipv4.conf.all.rp_filter" = 1;
		"net.ipv4.conf.default.rp_filter" = 1;
		"net.ipv4.conf.all.accept_redirects" = 0;
		"net.ipv4.conf.default.accept_redirects" = 0;
		"net.ipv4.conf.all.secure_redirects" = 0;
		"net.ipv4.conf.default.secure_redirects" = 0;
		"net.ipv6.conf.all.accept_redirects" = 0;
		"net.ipv6.conf.default.accept_redirects" = 0;
		"net.ipv4.conf.all.send_redirects" = 0;
		"net.ipv4.conf.default.send_redirects" = 0;
		"net.ipv4.conf.all.accept_source_route" = 0;
		"net.ipv4.conf.default.accept_source_route" = 0;
		"net.ipv6.conf.all.accept_source_route" = 0;
		"net.ipv6.conf.default.accept_source_route" = 0;
		"net.ipv4.conf.all.log_martians" = 0;
		"net.ipv4.conf.default.log_martians" = 0;
		"net.ipv4.icmp_echo_ignore_broadcasts" = 1;
		"net.ipv4.icmp_ignore_bogus_error_responses" = 1;
		"net.ipv4.tcp_syncookies" = 1;
		"net.ipv4.tcp_rfc1337" = 1;
		"net.ipv4.tcp_timestamps" = 0;
		"net.ipv4.ip_forward" = 0;
		"net.ipv6.conf.all.forwarding" = 0;
		"net.ipv6.conf.all.use_tempaddr" = 2;
	};

	nix.settings.allowed-users = [ "@users" ];
}
