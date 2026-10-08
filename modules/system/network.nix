{ lib, ... }:
{
	networking = {
		networkmanager.enable = true;
		firewall = {
			enable = true;
			allowedTCPPorts = [
				59010   # gpu-screen-recorder relay (msnap)
				59011   # gpu-screen-recorder relay (msnap)
				25565   # Minecraft server (LAN play)
			];
			allowedUDPPorts = [
				59010
				59011
			];
		};

		networkmanager.wifi = {
			powersave = true;
			scanRandMacAddress = true;
			macAddress = "random";  # per-connection
		};
	};

	# Don't wait for network at boot - Wi-Fi laptop, no remotely-mounted filesystems
	systemd.services.NetworkManager-wait-online.enable = lib.mkForce false;

	# Prevent NetworkManager restart during nixos-rebuild - avoids WiFi drop
	systemd.services.NetworkManager.restartIfChanged = lib.mkForce false;
}
