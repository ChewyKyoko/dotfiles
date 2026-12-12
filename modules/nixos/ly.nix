{ pkgs, ... }:
let
	# NixOS' xsession-wrapper fake-activates graphical-session.target for
	# sessions it does not recognize as systemd-aware, but UWSM manages
	# that target itself, and then `uwsm start` refuses to launch the
	# compositor: "A compositor or graphical-session* target is already
	# active!". This wrapper skips the fake activation and just sources
	# the profile before exec'ing the session command.
	ly-session-wrapper = pkgs.writeScript "ly-wayland-wrapper" ''
		#! ${pkgs.bash}/bin/bash
		set -e
		. /etc/profile
		if test -f "$HOME/.profile"; then
			. "$HOME/.profile"
		fi
		cd "$HOME"

		mkdir -p "''${XDG_DATA_HOME:-$HOME/.local/share}"

		# Marks the session as systemd-aware so nothing tries to fake
		# graphical-session.target before uwsm starts.
		export XDG_CURRENT_DESKTOP="''${XDG_CURRENT_DESKTOP:-X-NIXOS-SYSTEMD-AWARE}"

		exec "$@"
	'';
in
{
	services.displayManager = {
		ly = {
			enable = true;
			x11Support = false;
			settings.setup_cmd = "${ly-session-wrapper}";
		};
	};
}
