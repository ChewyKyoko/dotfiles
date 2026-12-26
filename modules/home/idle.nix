{ pkgs, ... }:

let
	lock = "${pkgs.procps}/bin/pidof swaywardlock >/dev/null || ${pkgs.swaywardlock}/bin/swaywardlock -f";

	batteryWarn = pkgs.writeShellScriptBin "battery-warn" ''
		notify=${pkgs.libnotify}/bin/notify-send
		thresholds=(20 10 5)
		notified=

		while :; do
			for dir in /sys/class/power_supply/BAT*; do
				[ -r "$dir/capacity" ] || continue
				read -r capacity < "$dir/capacity"
				read -r status < "$dir/status"
				if [ "$status" != Discharging ]; then
					notified=
					continue
				fi
				level=
				for t in "''${thresholds[@]}"; do
					[ "$capacity" -le "$t" ] && level=$t
				done
				[ -n "$level" ] || continue
				case " $notified " in
					*" $level "*) continue ;;
				esac
				urgency=normal
				[ "$level" -le 10 ] && urgency=critical
				if "$notify" -u "$urgency" -a Battery -i battery-caution "Battery low" "$capacity% remaining. Plug in the charger."; then
					notified="$notified $level"
				fi
			done
			${pkgs.coreutils}/bin/sleep 30
		done
	'';
in
{
	home.packages = [ pkgs.wlopm pkgs.swaywardlock ];

	xdg.configFile."swaywardlock/config.kdl".source = ../../dotfiles/swaywardlock/config.kdl;

	services.swayidle = {
		enable = true;
		# no -w: it would block the later timeouts while the lock screen is running.
		timeouts = [
			{
				timeout = 300;
				command = lock;
			}
			{
				timeout = 600;
				command = "${pkgs.wlopm}/bin/wlopm --off '*'";
				resumeCommand = "${pkgs.wlopm}/bin/wlopm --on '*'";
			}
			{
				timeout = 1200;
				command = "${pkgs.systemd}/bin/systemctl suspend";
			}
		];
		events = {
			"before-sleep" = lock;
			"after-resume" = "${pkgs.wlopm}/bin/wlopm --on '*'";
		};
	};

	systemd.user.services.battery-warn = {
		Unit = {
			Description = "Low battery notifications";
			ConditionPathExistsGlob = "/sys/class/power_supply/BAT*";
		};
		Service = {
			ExecStart = "${batteryWarn}/bin/battery-warn";
			Restart = "always";
			RestartSec = 10;
		};
		Install.WantedBy = [ "default.target" ];
	};
}
