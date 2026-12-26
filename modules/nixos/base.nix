{ pkgs, lib, ... }:
{
	imports = [
		./security.nix
	];

	boot = {
		kernelPackages = pkgs.linuxPackages_latest;
		initrd.systemd.enable = true;
		kernel.sysctl = {
			"vm.max_map_count" = 2147483642;
			"vm.swappiness" = 100;
		};
		loader.systemd-boot.enable = true;
		loader.systemd-boot.configurationLimit = 10;
		loader.efi.canTouchEfiVariables = true;
	};

	time.timeZone = "America/Paramaribo";
	i18n = {
		defaultLocale = "en_US.UTF-8";
		extraLocaleSettings = {
			LC_TIME = "en_US.UTF-8";
			LC_MEASUREMENT = "en_US.UTF-8";
		};
	};

	environment.defaultPackages = [ ];

	users.users.kyoko = {
		isNormalUser = true;
		uid = 1000;
		extraGroups = [ "wheel" ];
	};

	# Kill memory hogs before the system freezes (OOM protection)
	# enable is on by default; user slices need explicit opt-in
	systemd.oomd.enableUserSlices = true;

	systemd.oomd.settings.OOM = {
		DefaultMemoryPressureLimit = "60%";
		DefaultMemoryPressureDurationSec = "10s";
	};

	systemd.slices."user".sliceConfig = {
		MemoryMin = "1G";
		TasksMax = 2048;
	};

	# No caps on system.slice: every system service shares it, so a slice-wide
	# MemoryMax OOMs unrelated daemons and can freeze the session.

	systemd.user.slices."app".sliceConfig = {
		TasksMax = 2048;
		ManagedOOMMemoryPressure = "kill";
	};

	systemd.user.slices."app-graphical".sliceConfig = {
		TasksMax = 1024;
	};

	systemd.slices."user-1000".sliceConfig = {
		MemoryMin = "1G";
		MemorySwapMax = "0";
	};
	systemd.services."user@".serviceConfig.MemoryMin = "1G";

	nix = {
		settings = {
			experimental-features = [ "nix-command" "flakes" ];
			auto-optimise-store = true;
			warn-dirty = false;
			min-free = 5000000000;      # auto-GC when <5GB free
			max-free = 10000000000;    # stop GC when 10GB freed
			max-jobs = 2;
			cores = 2;
			sandbox-dev-shm-size = "1G";
			keep-derivations = false;
			keep-outputs = false;
			compress-build-log = false;
			extra-substituters = [ "https://nix-community.cachix.org" ];
			extra-trusted-public-keys = [
				"nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
			];
		};
		extraOptions = ''
			builders-use-substitutes = true
		'';
	};
	documentation.enable = false;

	# Required for dconf settings (GTK apps, etc.). Without this,
	# GUI apps can hang on launch waiting for the dconf service.
	programs.dconf.enable = true;

	# GTK icon cache - speeds up icon lookups for all GTK apps.
	# Defaults to false on Wayland-only systems without xserver.
	gtk.iconCache.enable = true;

	environment.systemPackages = with pkgs; [
		hicolor-icon-theme
		tree
		gparted
		file-roller
		blueman
		networkmanagerapplet
		pwvucontrol
		alsa-utils
	];

	# Electron/Wayland support (Hermes desktop, VS Code, etc.)
	environment.sessionVariables.NIXOS_OZONE_WL = "1";

	# Pin GTK/XWayland scaling at 1x (matches Mango eDP-1 scale:1)
	environment.sessionVariables.GDK_SCALE = "1";

	zramSwap = {
		enable = true;
		priority = 100;
		memoryPercent = lib.mkDefault 30;
	};

	environment.etc."systemd/zram-generator.conf.d/99-sakura.conf".text = "[zram0]\noptions = discard=pages\n";

	# tmpfs keeps temp files in RAM and out of the disk.
	# 25% avoids /tmp eating all RAM; raise if large builds fail.
	boot.tmp.useTmpfs = true;
	boot.tmp.tmpfsSize = "15%";
	fileSystems."/var/tmp" = {
		device = "none";
		fsType = "tmpfs";
		options = [ "size=512M" "mode=1777" "nosuid" "nodev" ];
	};
	# /var/log stays on disk: journald persistent with caps below, logrotate on.

	system.stateVersion = "26.05";

	# Journal to tmpfs - fewer disk writes, logs survive until reboot.
	# Capped so a log flood cannot exhaust RAM.
	services.journald.storage = "persistent";
	services.journald.extraConfig = ''
		SystemMaxUse=512M
		SystemKeepFree=1G
		RuntimeMaxUse=64M
		RuntimeKeepFree=16M
	'';
}
