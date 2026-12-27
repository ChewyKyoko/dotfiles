{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Upstream master (nightly compositor). Lockfile rev is the pin; check
    # mangowm changelog before any flake update.
    mangowm = {
      url = "github:mangowm/mango";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Personal fork publishing msnap releases; no tags. Lockfile rev is the pin.
    msnap = {
      url = "github:xtheeq/msnap";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Community Zen Browser flake. Lockfile rev is the pin.
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Fork providing the Nix packaging; compare against upstream opencode
    # before updating. Lockfile rev is the pin.
    opencode = {
      url = "github:GutMutCode/opencode-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    herdr-app-nix = {
      url = "github:rodeyseijkens/herdr-app-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    antigravity = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    codex-cli-nix = {
      url = "github:sadjow/codex-cli-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    t3code = {
      url = "github:clementpoiret/t3code-flake";
    };
    # Community packaging of upstream Flea (thisisgm/flea) release binaries
    # in an FHS env. Its nixpkgs input follows ours; lockfile rev is the pin.
    nixarchy-flea = {
      url = "github:olafkfreund/nixarchy-flea";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      stylix,
      mangowm,
      msnap,
      zen-browser,
      firefox-addons,
      opencode,
      herdr-app-nix,
      antigravity,
      codex-cli-nix,
      t3code,
      nixarchy-flea,
      ...
  }:
    let
      system = "x86_64-linux";

      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
        };
        overlays = [
          (import ./overlays { })
          mangowm.overlays.default
          opencode.overlays.default
          (final: prev: { herdr-app = herdr-app-nix.packages.${system}.herdr-app; herdr-core = herdr-app-nix.packages.${system}.herdr-core; })
          antigravity.overlays.default
          codex-cli-nix.overlays.default
          t3code.overlays.default
          msnap.overlays.default
          nixarchy-flea.overlays.default
        ];
      };

      mkHost =
        {
          hostName,
          user ? "kyoko",
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            ./hosts/${hostName}
            home-manager.nixosModules.home-manager
            mangowm.nixosModules.mango
            stylix.nixosModules.stylix
            nixarchy-flea.nixosModules.flea
            { nixpkgs.pkgs = pkgs; }
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.users.${user} = {
                imports = [
                  (import ./hosts/${hostName}/home.nix)
                  mangowm.hmModules.mango
                  zen-browser.homeModules.beta
                  nixarchy-flea.homeManagerModules.flea
                ];
              };
              home-manager.backupFileExtension = "backup";
                home-manager.extraSpecialArgs = {
                  inherit
                    mangowm
                    msnap
                    firefox-addons
                    ;
                };
            }
          ];
        };
    in
    {
      nixosConfigurations = {
        # Template for a future PC; fill hardware UUIDs before building.
        RoundBox = mkHost { hostName = "RoundBox"; };
        Sakura = mkHost { hostName = "Sakura"; };
      };

      overlays.default = import ./overlays { };

      checks.${system}.scripts = pkgs.runCommand "script-checks" {
        nativeBuildInputs = [
          pkgs.shellcheck
          pkgs.nodejs
        ];
      } ''
        shellcheck ${./dotfiles/config/quickshell/scripts}/*.sh ${./dotfiles/config/quickshell/scripts/set-theme}
        for f in ${./dotfiles/config/quickshell/scripts}/*.sh ${./dotfiles/config/quickshell/scripts/set-theme}; do
          bash -n "$f"
        done
        node --check ${./dotfiles/zen/extension}/background.js
        node --check ${./dotfiles/zen/extension}/content.js
        node --check ${./dotfiles/zen/extension}/options.js
        node --check ${./dotfiles/zen/extension}/popup.js
        node --check ${./dotfiles/config/quickshell/utilities/emoji/EmojiLogic.js}
        touch $out
      '';
    };
}
