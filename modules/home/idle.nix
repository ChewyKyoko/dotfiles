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

	xdg.configFile."swaylock/config".text = ''
		image=${../../dotfiles/wallpapers/wallpaper.jpg}
		scaling=fill
		effect-blur=8x8
		clock
		indicator
		timestr=%H:%M
		datestr=%A, %d %B
		font=Mononoki Nerd Font
		font-size=48
		text-color=c5c9c5ff
		ring-color=8ba4b0ff
		line-color=c5c9c5ff
		inside-color=181616cc
		inside-clear-color=181616cc
		inside-caps-lock-color=c4b28acc
		inside-ver-color=181616cc
		inside-wrong-color=181616cc
		key-hl-color=8ba4b0ff
		ring-ver-color=8ba4b0ff
		ring-wrong-color=c4746eff
		ring-clear-color=625e5aff
		separator-color=18161600
		bs-hl-color=8ba4b0ff
		caps-lock-key-hl-color=181616ff
		indicator-radius=110
		indicator-thickness=8
		fade-in=0.2
		grace=1
		dumb-layout
	'';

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
