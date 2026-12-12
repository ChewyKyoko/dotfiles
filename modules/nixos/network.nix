{ lib, ... }:
{
	networking = {
		networkmanager = {
			enable = true;
			dns = "systemd-resolved";
		};
		firewall = {
			enable = true;
		};

		networkmanager.wifi = {
			powersave = true;
			scanRandMacAddress = true;
			macAddress = "random";  # per-connection
		};
	};

	services.resolved = {
		enable = true;
		settings.Resolve = {
			DNSOverTLS = "opportunistic";
			# Router strips DNSSEC signatures; allow-downgrade still fails.
			DNSSEC = "no";
			LLMNR = false;
			MulticastDNS = false;
			Cache = true;
			FallbackDNS = [ "9.9.9.9" "149.112.112.112" ];
		};
	};

	# Don't wait for network at boot - Wi-Fi laptop, no remotely-mounted filesystems
	systemd.services.NetworkManager-wait-online.enable = lib.mkForce false;

	# Prevent NetworkManager restart during nixos-rebuild - avoids WiFi drop
	systemd.services.NetworkManager.restartIfChanged = lib.mkForce false;
}
