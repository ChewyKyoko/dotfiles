{ config, lib, pkgs, ... }:
let
	c = hex: "0x${hex}ff";
	col = config.lib.stylix.colors;

	launch = {
		terminal   = "SUPER,Return,spawn,footclient";
		files      = "SUPER,e,spawn,flea --gui";
		winvm      = "SUPER+ALT,w,spawn,winrdp";
	};

	quickshell = {
		launcher  = "SUPER,r,spawn,quickshell --config quickshell ipc call appLauncher toggle";
		clipboard = "SUPER+SHIFT,v,spawn,quickshell --config quickshell ipc call clipMenu toggle";
		emoji     = "SUPER,period,spawn,quickshell --config quickshell ipc call emojiMenu toggle";
		wallpaper = "SUPER+SHIFT,w,spawn,quickshell --config quickshell ipc call wallpaperSelector toggle";
		connectivity = "SUPER+SHIFT,n,spawn,quickshell --config quickshell ipc call connectivitySettings toggle";
	};

	media = {
		volup     = "none,XF86AudioRaiseVolume,spawn,wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+";
		voldown   = "none,XF86AudioLowerVolume,spawn,wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
		mute      = "none,XF86AudioMute,spawn,wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
		micmute   = "none,XF86AudioMicMute,spawn,wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
		togglemic = "SUPER,a,spawn,wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
		brightup  = "none,XF86MonBrightnessUp,spawn,brightnessctl set 5%+";
		brightdown = "none,XF86MonBrightnessDown,spawn,brightnessctl set 5%-";
	};

	nav = {
		reload    = "SUPER+SHIFT,r,reload_config";
		kill      = "SUPER+SHIFT,c,killclient,";
		fullscreen = "SUPER,f,togglefullscreen,";
		minimized = "SUPER+SHIFT,minus,minimized,";
		quit      = "SUPER,Escape,spawn,uwsm stop";
		lock      = "SUPER+SHIFT,Escape,spawn,swaywardlock -f";
		zoom      = "ALT,s,zoom,";
		focuslast = "SUPER,u,focuslast";
		focusstack = "SUPER,Tab,focusstack,next";
		switch_layout = "SUPER,n,switch_layout";
		togglefloat = "SUPER,space,togglefloating,";
	};

	vim_focus = {
		left  = "SUPER,h,focusdir,left";
		down  = "SUPER,j,focusdir,down";
		up    = "SUPER,k,focusdir,up";
		right = "SUPER,l,focusdir,right";
	};

	vim_move = {
		left  = "SUPER+SHIFT,h,exchange_client,left";
		down  = "SUPER+SHIFT,j,exchange_client,down";
		up    = "SUPER+SHIFT,k,exchange_client,up";
		right = "SUPER+SHIFT,l,exchange_client,right";
	};

	alt_focus = {
		left  = "ALT,Left,focusdir,left";
		down  = "ALT,Down,focusdir,down";
		up    = "ALT,Up,focusdir,up";
		right = "ALT,Right,focusdir,right";
	};

	alt_move = {
		left  = "SUPER+SHIFT,Left,exchange_client,left";
		down  = "SUPER+SHIFT,Down,exchange_client,down";
		up    = "SUPER+SHIFT,Up,exchange_client,up";
		right = "SUPER+SHIFT,Right,exchange_client,right";
	};

	tag_view = map (n: "Super,${toString n},view,${toString n},0") (lib.range 1 6);
	tag_move = map (n: "Alt,${toString n},tag,${toString n},0") (lib.range 1 6);
	tag_toggle_view = map (n: "Super+Shift,${toString n},toggleview,${toString n}") (lib.range 1 6);
	tag_toggle_tag = map (n: "ctrl+Super,${toString n},toggletag,${toString n}") (lib.range 1 6);

	layout = {
		set_tile     = "CTRL+SUPER,i,setlayout,tile";
		set_scroller = "CTRL+SUPER,l,setlayout,scroller";
		incmaster    = "SUPER,equal,incnmaster,1";
		decmaster    = "SUPER,minus,incnmaster,-1";
	};

	view = {
		left = "SUPER,Left,viewtoleft,0";
		left_with_client = "CTRL,Left,viewtoleft_have_client,0";
		right = "SUPER,Right,viewtoright,0";
		right_with_client = "CTRL,Right,viewtoright_have_client,0";
		tag_left  = "CTRL+SUPER,Left,tagtoleft,0";
		tag_right = "CTRL+SUPER,Right,tagtoright,0";
	};

	axis = [
		"SUPER,UP,viewtoleft_have_client"
		"SUPER,DOWN,viewtoright_have_client"
		"alt,UP,focusdir,left"
		"alt,DOWN,focusdir,right"
		"shift+super,UP,exchange_client,left"
		"shift+super,DOWN,exchange_client,right"
	];

	gestures = [
		"none,left,3,focusdir,left"
		"none,right,3,focusdir,right"
		"none,up,3,focusdir,up"
		"none,down,3,focusdir,down"
		"none,left,4,viewtoleft_have_client"
		"none,right,4,viewtoright_have_client"
		"none,up,4,toggleoverview,1"
		"none,down,4,toggleoverview,1"
	];

	msnap = {
		gui    = "none,Print,spawn,msnap gui";
		region = "SHIFT,Print,spawn_shell,msnap shot --region";
		cast   = "ALT,Print,spawn_shell,msnap cast --toggle --region";
	};

	mouse = [
		"SUPER,btn_left,moveresize,move"
		"SUPER,btn_right,moveresize,curresize"
		"SUPER+CTRL,btn_left,minimized"
		"SUPER+CTRL,btn_right,killclient"
	];
in {
	services.cliphist.enable = true;

	wayland.windowManager.mango = {
		enable = true;

		settings = {
			xwayland_persistence = 1;
			no_border_when_single = 0;
			smart_gaps = 0;
			drag_tile_to_tile = 1;
			cursor_size = 24;

			border_radius = 13;
			no_radius_when_single = 0;
			border_px = 2;
			auto_reload_config = 1;
			root_color = c col.base00-hex;
			border_color = c col.base02-hex;
			focus_color = c col.base0D-hex;
			maximized_screen_color = c col.base0D-hex;
			urgent_color = c col.base08-hex;
			scratchpad_color = c col.base03-hex;
			global_color = c col.base02-hex;
			overlay_color = c col.base04-hex;
			focused_opacity = 1.0;
			unfocused_opacity = 1.0;

			blur = 0;
			blur_layer = 0;
			blur_optimized = 1;
			blur_params_radius = 5;
			blur_params_num_passes = 2;

			shadows = 0;
			layer_shadows = 0;

			animations = 1;
			layer_animations = 1;
			animation_type_open = "slide";
			animation_type_close = "slide";
			animation_fade_in = 1;
			animation_fade_out = 1;
			tag_animation_direction = 1;
			zoom_initial_ratio = 0.4;
			zoom_end_ratio = 0.8;
			fade_in_begin_opacity = 0.5;
			fade_out_begin_opacity = 0.8;
			animation_duration_move = 120;
			animation_duration_open = 100;
			animation_duration_tag = 100;
			animation_duration_close = 140;
			animation_duration_focus = 0;
			animation_curve_open = "0.46,1.0,0.29,1";
			animation_curve_move = "0.46,1.0,0.29,1";
			animation_curve_tag = "0.46,1.0,0.29,1";
			animation_curve_close = "0.08,0.92,0,1";
			animation_curve_focus = "0.46,1.0,0.29,1";
			animation_curve_opacity_fade_out = "0.5,0.5,0.5,0.5";
			animation_curve_opacity_fade_in = "0.46,1.0,0.29,1";

			new_is_master = 1;
			default_master_factor = 0.55;
			default_master_count = 1;
			gap_inner_horizontal = 5;
			gap_inner_vertical = 5;
			gap_outer_horizontal = 5;
			gap_outer_vertical = 5;

			scroller_structs = 20;
			scroller_default_proportion = 0.8;
			scroller_focus_center = 0;
			scroller_prefer_center = 0;
			edge_scroller_pointer_focus = 1;
			scroller_default_proportion_single = 1.0;
			scroller_proportion_preset = [ "0.5" "0.8" "1.0" ];

			hotarea_size = 10;
			enable_hotarea = 1;
			overview_gap_inner = 5;
			overview_gap_outer = 30;

			focus_on_activate = 1;
			sloppy_focus = 1;
			warp_cursor = 1;
			focus_cross_monitor = 0;
			focus_cross_tag = 0;

			enable_floating_snap = 1;
			snap_distance = 30;
			scratchpad_width_ratio = 0.8;
			scratchpad_height_ratio = 0.9;

			repeat_rate = 25;
			repeat_delay = 600;
			numlock_on = 0;
			xkb_rules_layout = "us";
			axis_bind_apply_timeout = 100;

			disable_trackpad = 0;
			tap_to_click = 1;
			tap_and_drag = 1;
			drag_lock = 1;
			trackpad_natural_scrolling = 0;
			swipe_min_threshold = 1;

			mouse_natural_scrolling = 0;

			window_rule = [
				# Summon-by-key utilities: overlay = always top layer (above
				# fullscreen), global = visible on every tag. Without this a
				# fullscreen foot/Zen hides a freshly spawned Flea.
				"is_floating:1,is_overlay:1,is_global:1,width:0.85,height:0.85,app_id:com.thisisgm.flea"
				"is_floating:1,is_overlay:1,is_global:1,width:0.85,height:0.85,app_id:com.thisisgm.flea.picker"
				"is_floating:1,is_overlay:1,is_global:1,width:0.8,height:0.8,app_id:blueman-manager"
				"is_floating:1,is_overlay:1,is_global:1,width:0.8,height:0.8,app_id:nm-connection-editor"
				"is_floating:1,is_overlay:1,is_global:1,width:0.8,height:0.8,app_id:xdg-desktop-portal"
				"is_floating:1,is_overlay:1,is_global:1,width:0.8,height:0.8,app_id:xdg-desktop-portal-gtk"
				"is_floating:1,is_overlay:1,is_global:1,width:0.31,height:0.28,title:Picture-in-Picture"
				"is_floating:1,is_overlay:1,title:Save As..."
				"is_floating:1,is_overlay:1,title:Open File..."
				"is_floating:1,is_overlay:1,title:Library"
				"is_floating:1,is_overlay:1,title:Properties"
				"is_floating:1,is_overlay:1,title:Preferences"
				"is_floating:1,app_id:mpv"
			];

			tag_rule = map (n: "id:${toString n},layout_name:tile") (lib.range 1 6);

			monitor_rule = [ "name:^eDP-1$,scale:1" ];

			axisbind = axis;
			gesturebind = gestures;

			bind = [
				launch.terminal
				launch.files
				launch.winvm
				quickshell.launcher
				quickshell.clipboard
				quickshell.emoji
				quickshell.wallpaper
				quickshell.connectivity
				media.volup
				media.voldown
				media.mute
				media.micmute
				media.togglemic
				media.brightup
				media.brightdown
				nav.reload
				nav.kill
				nav.fullscreen
				nav.minimized
				nav.quit
				nav.lock
				nav.zoom
				nav.focuslast
				nav.focusstack
				nav.switch_layout
				nav.togglefloat
				vim_focus.left
				vim_focus.down
				vim_focus.up
				vim_focus.right
				vim_move.left
				vim_move.down
				vim_move.up
				vim_move.right
				alt_focus.left
				alt_focus.down
				alt_focus.up
				alt_focus.right
				alt_move.left
				alt_move.down
				alt_move.up
				alt_move.right
				msnap.gui
				msnap.region
				msnap.cast
				layout.set_tile
				layout.set_scroller
				layout.incmaster
				layout.decmaster
				view.left
				view.left_with_client
				view.right
				view.right_with_client
				view.tag_left
				view.tag_right
			] ++ tag_view ++ tag_move ++ tag_toggle_view ++ tag_toggle_tag;

			mousebind = mouse;
		};

		bottomPrefixes = [ "source" ];

		systemd = {
			enable = false;
		};

		# Pinned mango parses exec_once (underscore), not exec-once.
		# Verified in src/config/option_defs.c. Do not "fix".
		extraConfig = "exec_once=~/.config/mango/autostart.sh";
	};

	home.file.".config/mango/autostart.sh" = {
		text = ''
			foot --server &
			${pkgs.mate-polkit}/libexec/polkit-mate-authentication-agent-1 &
			CACHE_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
			WALLPAPER_STATE="$CACHE_DIR/current-wallpaper"
			mkdir -p "$CACHE_DIR"
			if [ -f "$WALLPAPER_STATE" ]; then
				WALLPAPER="$(cat "$WALLPAPER_STATE")"
			else
				WALLPAPER=${../../dotfiles/wallpapers/wallpaper.jpg}
			fi
			jq -n --arg p "$WALLPAPER" '{wallpaper_path: $p}' > "$CACHE_DIR/wallpaper-state.json"
			waited=0
			while [ "$waited" -lt 50 ]; do
				${pkgs.pipewire}/bin/pw-metadata -n default 2>/dev/null | ${pkgs.gnugrep}/bin/grep -q 'default.audio.sink' && break
				${pkgs.coreutils}/bin/sleep 0.2
				waited=$((waited + 1))
			done
			{ systemd-run --user --scope --slice=session.slice --quiet --property=CPUWeight=10000 quickshell --config quickshell || quickshell --config quickshell; } &
		'';
		executable = true;
	};

	# Respawn mango on segfault. The shell must be restarted manually after.
	xdg.configFile."systemd/user/wayland-wm@mango.service.d/restart.conf".text = ''
		[Service]
		Restart=on-failure
		RestartSec=1s
		CPUWeight=10000
	'';
}
