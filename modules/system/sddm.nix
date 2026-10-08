{ pkgs, ... }:
let
	# Qt set needed in both scopes below (greeter runtime + session).
	qtGreeterDeps = with pkgs.kdePackages; [
		qt5compat
		qtmultimedia
		qtsvg
		qtvirtualkeyboard
	];
in
{
	services.displayManager = {
		defaultSession = "mango-uwsm";

		sddm = {
			enable = true;
			wayland.enable = true;
			theme = "enfield";
			package = pkgs.kdePackages.sddm;
			extraPackages = [ pkgs.enfield ] ++ qtGreeterDeps;
		};
	};

	environment.systemPackages = [ pkgs.enfield ] ++ (with pkgs.kdePackages; [ qtsvg qtvirtualkeyboard ]);
}
