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
		accent = "#cccccc"
		cursor = "#c5c5c5"
		foreground = "#c5c5c5"
		background = "#181818"
		selection_foreground = "#181818"
		selection_background = "#cccccc"

		color0 = "#2c2c2c"
		color1 = "#888888"
		color2 = "#777777"
		color3 = "#aaaaaa"
		color4 = "#cccccc"
		color5 = "#a2a2a2"
		color6 = "#bbbbbb"
		color7 = "#5f5f5f"
		color8 = "#393939"
		color9 = "#888888"
		color10 = "#777777"
		color11 = "#999999"
		color12 = "#cccccc"
		color13 = "#a2a2a2"
		color14 = "#bbbbbb"
		color15 = "#c5c5c5"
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
		brightnessctl
		wl-clipboard
		ffmpeg
		python3
		gh
		uv
		herdr-app
		herdr-core
		google-antigravity-cli
		codex
		(t3code-desktop.override {
			enableAntigravity = true;
			enableOpenCode = true;
		})
		msnap
		jq               # JSON parsing (msnap dep, called via PATH)
		libnotify        # notify-send for winrdp.sh/generate-thumbs.sh (PATH)
		mate-polkit       # polkit auth agent (gparted, etc.)
		transmission_4-gtk
		freerdp
		(writeScriptBin "winrdp" (builtins.readFile ../../dotfiles/config/quickshell/scripts/winrdp.sh))
	];

	# Hide blueman/nm-applet autostarts; apps stay installed for on-demand use.
	xdg.configFile."autostart/blueman.desktop".text = "[Desktop Entry]\nType=Application\nHidden=true\n";
	xdg.configFile."autostart/nm-applet.desktop".text = "[Desktop Entry]\nType=Application\nHidden=true\n";

	xdg.configFile."equibop/settings/quickCss.css".source = ../../dotfiles/config/equibop/quickCss.css;

	# herdr-core template: GUI panel launches classified opencode terminals
	# (pane program is sh, template name carries the agent label).
	xdg.configFile."herdr-core/templates/opencode.md".text = "---\ndescription: OpenCode agent\ncommand: exec opencode\nready: quiet\n---\n";

	home.file = {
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
