{ config, pkgs, lib, ... }:
{
	programs.uwsm = {
		enable = true;
		package = pkgs.uwsm;
		waylandCompositors = {
			mango = {
				prettyName = "Mango";
				comment = "Mango Wayland Compositor managed by UWSM";
				binPath = "/run/current-system/sw/bin/mango";
			};
		};
	};

	# Tell the upstream mango module not to create a plain desktop entry
	# (UWSM generates "Mango (UWSM)" — we only want that one)
	programs.mango.enable = true;
	programs.mango.addLoginEntry = false;
	programs.mango.package = pkgs.mango.overrideAttrs (old: {
		postInstall = (old.postInstall or "") + ''
			rm -f $out/share/wayland-sessions/mango.desktop
		'';
	});

	programs.steam = {
		enable = true;
	};

	# Flea replaces Nautilus as file manager. htmlPreview pulls in QtWebEngine
	# (large closure), so it stays off; the HM module reuses this package.
	programs.flea = {
		enable = true;
		htmlPreview = false;
	};

	xdg.portal = {
		wlr.settings.screencast = {
			chooser_type = "none";
		};
		config.mango = lib.mkForce {
			default = [ "gtk" ];
			"org.freedesktop.impl.portal.ScreenCast" = "wlr";
			"org.freedesktop.impl.portal.Screenshot" = "wlr";
			"org.freedesktop.impl.portal.Secret" = "gnome-keyring";
			"org.freedesktop.impl.portal.FileChooser" = "flea;gtk";
			"org.freedesktop.impl.portal.Inhibit" = "none";
		};
	};

	programs.nh = {
		enable = true;
		flake = "/etc/nixos";
	};

	stylix = {
		enable = true;
		base16Scheme = ../../dotfiles/base16-monochrome.yaml;
		image = ../../dotfiles/wallpapers/wallpaper.jpg;
		polarity = "dark";
		opacity.terminal = 0.8;
		cursor.package = pkgs.bibata-cursors;
		cursor.name = "Bibata-Modern-Ice";
		cursor.size = 24;
		fonts = {
			monospace = {
				package = pkgs.nerd-fonts.mononoki;
				name = "Mononoki Nerd Font";
			};
			sansSerif = {
				package = pkgs.inter;
				name = "Inter";
			};
			sizes = {
				applications = 14;
				desktop = 11;
				popups = 11;
				terminal = 13;
			};
		};

		targets = {
			gtk.enable = true;
			qt.enable = true;
		};
	};

	security.rtkit.enable = true;
	security.pam.services.swaylock = { };
	security.pam.services.swaywardlock = { };

	# Key-only SSH (herdr mobile app connects over SSH with its own key)
	services.openssh = {
		enable = true;
		settings.PasswordAuthentication = false;
	};

	# gpu-screen-recorder - GPU-based screencast (used by msnap)
	programs.gpu-screen-recorder.enable = true;

	# Module only wraps gsr-kms-server - main binary also needs cap_sys_nice
	security.wrappers."gpu-screen-recorder" = {
		owner = "root";
		group = "root";
		capabilities = "cap_sys_nice+ep";
		source = "${pkgs.gpu-screen-recorder}/bin/.wrapped/gpu-screen-recorder";
	};

	# Quickshell needs qtmultimedia/qt5compat for rendering.
	environment.systemPackages = [
		pkgs.kdePackages.qtmultimedia
		pkgs.kdePackages.qt5compat
		pkgs.swaylock-effects
	];

	fonts.packages = with pkgs; [
		noto-fonts
		noto-fonts-cjk-sans
		noto-fonts-color-emoji
		material-symbols
	];

	# stylix.targets.qt sets platformTheme = "qt5ct" automatically
	qt.enable = true;
	qt.style = lib.mkDefault "adwaita-dark";

	hardware.bluetooth = {
		enable = true;
		powerOnBoot = false;
		settings = {
			General = {
				Experimental = true;
				FastConnectable = true;
			};
		};
	};

	services.fprintd.enable = false;
}
