{ config, lib, pkgs, ... }:

let
	userUid = config.users.users.kyoko.uid;
	usersGid = config.ids.gids.users;

	windowsUuid = "F2823DC9823D9359";
	windowsDevice = "/dev/disk/by-uuid/${windowsUuid}";
	windowsDeviceUnit = "dev-disk-by\\x2duuid-${windowsUuid}.device";
in
{
	virtualisation.libvirtd = {
		enable = true;

		# A laptop should not resume its guest state behind your back.
		onBoot = "ignore";
		onShutdown = "shutdown";

		qemu = {
			package = pkgs.qemu_kvm;
			swtpm.enable = true;
			runAsRoot = false;

			# runAsRoot=false turns DAC relabeling off by default, which leaves
			# libvirt's root-created NVRAM unreadable by the qemu user.
			verbatimConfig = ''
				dynamic_ownership = 1
			'';
		};
	};

	systemd.services.virtchd.enable = false;

	# Socket-activated only: libvirtd starts on first connection.
	# libvirt-guests stays wanted: its ExecStop is the graceful guest shutdown hook.
	systemd.services.libvirtd.wantedBy = lib.mkForce [ ];

	programs.virt-manager.enable = true;

	# libvirtd drives virt-manager; qemu-libvirtd gets group access to the
	# image by name, so kyoko must be in that group to set it.
	users.users.kyoko.extraGroups = [ "libvirtd" "qemu-libvirtd" ];

	# ntfs3 has no hibernation check. libntfs-3g's read-write probe rejects a
	# hibernated/Fast-Startup volume (hiberfil.sys) and an unclean logfile
	# without clearing either. x-systemd.requires gates the mount on this.
	systemd.services.ntfs-probe = {
		description = "Check the Windows NTFS volume before a read-write mount";
		requires = [ windowsDeviceUnit ];
		after = [ windowsDeviceUnit ];
		serviceConfig = {
			Type = "oneshot";
			# no RemainAfterExit: the probe re-runs on every mount, so an
			# unmount + Windows-hibernate cycle cannot slip through.
			ExecStart = "${pkgs.ntfs3g}/bin/ntfs-3g.probe --readwrite ${windowsDevice}";
		};
	};

	# Shared NTFS partition (existing Windows install) holds the VM images.
	# automount keeps it unmounted until the VM actually needs it, so a Linux
	# session does not hold the Windows filesystem writable the whole time.
	# kyoko owns everything; qemu-libvirtd only gets the explicit grants in
	# docs/windows-vm.md (traverse /mnt/windows and /mnt/windows/vm, read the
	# ISOs, read-write the qcow2). They are manual because NTFS modes live in
	# extended attributes, not in the Nix store.
	fileSystems."/mnt/windows" = {
		device = windowsDevice;
		fsType = "ntfs3";
		options = [
			"rw"
			"uid=${toString userUid}"
			"gid=${toString usersGid}"
			"umask=0077"
			"nofail"
			"x-systemd.automount"
			"x-systemd.idle-timeout=600"
			"x-systemd.requires=ntfs-probe.service"
			"x-systemd.rw-only"
		];
	};
}
