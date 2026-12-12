# shortcut: nixos-26.05 lacks intel-lpmd; drop this and pkgs/intel-lpmd.nix after a nixpkgs bump.
{ config, lib, pkgs, ... }:
let
	cfg = config.services.intel-lpmd;

	shippedConfigFiles = [
		"intel_lpmd_config.xml"
		"intel_lpmd_config_F6_M170.xml"
		"intel_lpmd_config_F6_M181.xml"
		"intel_lpmd_config_F6_M189.xml"
		"intel_lpmd_config_F6_M204.xml"
		"intel_lpmd_config_F6_M213.xml"
		"process_cpuset.xml"
	];

	packageConfigDir = "${cfg.package}/share/intel-lpmd";
in
{
	options.services.intel-lpmd = {
		enable = lib.mkEnableOption "Intel Low Power Mode Daemon";
		package = lib.mkPackageOption pkgs "intel-lpmd" { };

		configFile = lib.mkOption {
			type = lib.types.nullOr lib.types.path;
			default = null;
			description = "XML configuration passed to intel_lpmd with --config.";
		};
	};

	config = lib.mkIf cfg.enable {
		environment.systemPackages = [ cfg.package ];

		environment.etc = lib.genAttrs' shippedConfigFiles (name: {
			name = "intel_lpmd/${name}";
			value.source = "${packageConfigDir}/${name}";
		});

		services.dbus.packages = [ cfg.package ];
		systemd.packages = [ cfg.package ];

		systemd.services.intel_lpmd = {
			wantedBy = [ "multi-user.target" ];
			aliases = [ "org.freedesktop.intel_lpmd.service" ];
			serviceConfig.ExecStart = [
				""
				(lib.escapeShellArgs (
					[ (lib.getExe' cfg.package "intel_lpmd") "--systemd" "--dbus-enable" ]
					++ lib.optionals (cfg.configFile != null) [ "--config" "${cfg.configFile}" ]
				))
			];
		};
	};
}
