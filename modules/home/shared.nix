{ pkgs, lib, ... }:
{
	imports = [
		./helix.nix
		./zen-browser.nix
	];

	home.username = "kyoko";
	home.homeDirectory = "/home/kyoko";

	programs.git = {
		enable = true;
		settings = {
			user.name = "Kyoko Sagawara";
			user.email = "154745885+ChewyKyoko@users.noreply.github.com";
			init.defaultBranch = "main";
			push.autoSetupRemote = true;
		};
	};

	programs.bash = {
		enable = true;
		shellAliases = {
			btw = "echo i use nixos, btw";
		};
	};

	programs.starship = {
		enable = true;
		settings = {
			format = "$directory$character";
			directory = {
				format = "[$path]($style) ";
				style = "bright-black";
				truncation_length = 0;
				home_symbol = "";
			};
			character = {
				success_symbol = "[>](white)";
				error_symbol = "[>](bright-white)";
			};
		};
	};

	programs.foot = {
		enable = true;
		settings = {
			main = {
				pad = "5x5 center";
				"initial-window-mode" = "maximized";
			};
			security = {
				osc52 = "enabled";
			};
			scrollback = {
				lines = 2000;
				multiplier = 2.0;
				"indicator-format" = "line";
			};
			cursor = {
				"unfocused-style" = "hollow";
				blink = "yes";
			};
			mouse = {
				"hide-when-typing" = true;
			};
			"key-bindings" = {
				"search-start" = "Control+Shift+f";
			};
		};
	};

	stylix.targets.starship.enable = false;

	programs.quickshell = {
		enable = true;
		configs.quickshell = ../../dotfiles/config/quickshell;
	};

	# NixOS module owns the package (htmlPreview off there); HM only claims
	# the default file-manager role and the FileManager1 user service.
	programs.flea = {
		enable = true;
		defaultFileManager.enable = true;
	};

	# Flea state is user-writable (~/.local/state/flea/ui.json, rewritten on
	# exit), so a plain file would be clobbered. Seed once via activation:
	# only write when missing, so in-app changes (Ctrl++ density etc.) persist.
	home.activation.seedFleaUi = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
		ui="$HOME/.local/state/flea/ui.json"
		if [ ! -e "$ui" ]; then
			mkdir -p "$(dirname "$ui")"
			cat > "$ui" <<'EOF'
{
  "density": "comfortable",
  "display": {
    "textSize": {
      "mode": 20
    }
  }
}
EOF
		fi
	'';

	# Flea has no GTK/Stylix theming: it reads an Omarchy palette from
	# ~/.local/state/omarchy/current/theme/colors.toml and otherwise falls
	# back to its blue-grey defaults. Map our monochrome base16 onto the
	# Omarchy roles so Flea matches the rest of the desktop.
	xdg.stateFile."omarchy/current/theme/colors.toml".text = ''
		accent = "#8ba4b0"
		cursor = "#c5c9c5"
		foreground = "#c5c9c5"
		background = "#181616"
		selection_foreground = "#181616"
		selection_background = "#8ba4b0"

		color0 = "#282727"
		color1 = "#c4746e"
		color2 = "#87a987"
		color3 = "#c4b28a"
		color4 = "#8ba4b0"
		color5 = "#a292a3"
		color6 = "#8ea4a2"
		color7 = "#625e5a"
		color8 = "#393836"
		color9 = "#c4746e"
		color10 = "#87a987"
		color11 = "#b6927b"
		color12 = "#8ba4b0"
		color13 = "#a292a3"
		color14 = "#8ea4a2"
		color15 = "#c5c9c5"
	'';

	gtk = {
		enable = true;
		iconTheme = {
			name = "Papirus-Dark";
			package = pkgs.papirus-icon-theme;
		};
	};

	home.packages = with pkgs; [
		prismlauncher
		osu-lazer-bin
		mpv
		btop
		swaybg
		equibop
		grim
		slurp
		satty
		brightnessctl
		wl-clipboard
		ffmpeg
		nodejs
		gh
		uv
		devenv
		godot_4
		godot-mcp
		herdr
		msnap
		jq               # JSON parsing (msnap dep)
		libnotify        # notify-send (msnap dep)
		wayfreeze        # screen freeze before capture (msnap dep)
		mate-polkit       # polkit auth agent (gparted, etc.)
		gpu-screen-recorder  # screencast recording (msnap dep)

		(writeScriptBin "gdev" ''
			#!${pkgs.dash}/bin/dash
			PROJECT="''${1:-$HOME/godot-ai/test_project}"
			exec godot -e --path "$PROJECT"
		'')
		(writeScriptBin "grun" ''
			#!${pkgs.dash}/bin/dash
			PROJECT="''${1:-$HOME/godot-ai/test_project}"
			exec godot --path "$PROJECT"
		'')
		(writeScriptBin "gmcp" ''
			#!${pkgs.dash}/bin/dash
			exec godot-mcp
		'')
		(writeScriptBin "gclean" ''
			#!${pkgs.dash}/bin/dash
			PROJECT="''${1:-$HOME/godot-ai/test_project}"
			echo "Cleaning $PROJECT..."
			rm -rf "$PROJECT/.godot" "$PROJECT/.import" 2>/dev/null
			echo "Done."
		'')
	];

	xdg.configFile."equibop/settings/quickCss.css".source = ../../dotfiles/config/equibop/quickCss.css;

	home.file = {
		".local/share/applications/control-panel.desktop".text = lib.concatLines [
			"[Desktop Entry]"
			"Name=Control Panel"
			"Comment=System settings: sound, network, bluetooth, power"
			"Exec=quickshell --config quickshell ipc call controlPanel toggle"
			"Icon=preferences-system"
			"Terminal=false"
			"Type=Application"
			"Categories=Settings;"
		];
		# mpv-with-scripts bundles yt-dlp (see overlay); node is its JS runtime.
		".config/yt-dlp/config".text = "--js-runtimes node\n";
	};

	systemd.user.services.swaybg = {
		Unit = {
			Description = "Wayland wallpaper";
			After = [ "graphical-session.target" ];
			PartOf = [ "graphical-session.target" ];
		};
		Service = {
			Type = "simple";
			ExecStart = "${pkgs.writeShellScript "swaybg-wallpaper" ''
				cache="''${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/current-wallpaper"
				image=$(cat "$cache" 2>/dev/null || true)
				[ -f "$image" ] || image="${../../dotfiles/wallpapers/wallpaper.jpg}"
				exec ${pkgs.swaybg}/bin/swaybg -i "$image" -m fill
			''}";
			Restart = "always";
		};
		Install.WantedBy = [ "graphical-session.target" ];
	};

	systemd.user.services.swaybg-restart = {
		Unit.Description = "Restart wallpaper service";
		Service = {
			Type = "oneshot";
			ExecStart = "${pkgs.systemd}/bin/systemctl --user restart swaybg.service";
		};
	};

	systemd.user.paths.swaybg-wallpaper = {
		Unit.Description = "Restart wallpaper when selection changes";
		Path.PathChanged = "%h/.cache/quickshell/current-wallpaper";
		Path.Unit = "swaybg-restart.service";
		Install.WantedBy = [ "paths.target" ];
	};

	home.stateVersion = "26.05";
}
