{ pkgs, ... }:
{
	services.logind.settings = {
		Login.HandleLidSwitch = "suspend";
		Login.HandleLidSwitchExternalPower = "lock";
		Login.HandleLidSwitchDocked = "ignore";
	};

	systemd.services.set-charge-thresholds = {
		description = "Cap ThinkPad charge thresholds at 75-80%";
		wantedBy = [ "multi-user.target" ];
		unitConfig.ConditionPathExists = "/sys/class/power_supply/BAT0";
		script = ''
			echo 75 > /sys/class/power_supply/BAT0/charge_start_threshold
			echo 80 > /sys/class/power_supply/BAT0/charge_stop_threshold
		'';
		serviceConfig.Type = "oneshot";
	};

	systemd.services.apply-dmic-gain = {
		description = "Enable ThinkPad DMIC capture path, DRC and beamformer";
		unitConfig.ConditionPathExists = "/proc/asound/card0";
		path = [ pkgs.alsa-utils ];
		script = ''
			amixer -c0 cset name='Dmic0 Capture Switch' on
			amixer -c0 cset name='Dmic0 Capture DRC switch' on
			amixer -c0 cset name='Dmic0 Capture TDFB beam switch' on
		'';
		serviceConfig.Type = "oneshot";
	};

	# udev starts the DMIC setup only after the SOF card is registered.
	# USB runtime PM is governed by usbcore.autosuspend=5 in the Sakura
	# host profile; the previous SUBSYSTEM=="usb_device" rule never matched.
	services.udev.extraRules = ''
		ACTION=="add", SUBSYSTEM=="sound", KERNEL=="card0", TAG+="systemd", ENV{SYSTEMD_WANTS}+="apply-dmic-gain.service"
	'';
}
