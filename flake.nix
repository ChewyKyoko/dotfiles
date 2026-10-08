{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nvf = {
      url = "github:NotAShelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };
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
    msnap = {
      url = "github:xtheeq/msnap";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode = {
      url = "github:GutMutCode/opencode-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pi-flake = {
      url = "github:ChauDucToan/pi-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    herdr = {
      url = "github:herdrdev/herdr/v0.9.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-unstable = {
      url = "github:NixOS/nixpkgs/nixos-unstable";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      stylix,
      mangowm,
      nvf,
      msnap,
      zen-browser,
      firefox-addons,
      opencode,
      pi-flake,
      nixpkgs-unstable,
      herdr,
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
          (final: prev: {
            xorg = {
              inherit (prev) libxcb xcbutilwm;
            };
          })
          (final: prev: {
            gpu-screen-recorder = prev.gpu-screen-recorder.overrideAttrs (old: {
              postFixup = (old.postFixup or "") + ''
                							patchelf --add-rpath ${prev.libglvnd}/lib $out/bin/.wrapped/gpu-screen-recorder
                						'';
            });
          })
          mangowm.overlays.default
          opencode.overlays.default
          herdr.overlays.default
          (final: prev: {
            # Newer llama.cpp than pinned; re-check each update.
            llama-cpp-vulkan-next =
              nixpkgs-unstable.legacyPackages.${system}.llama-cpp-vulkan;
          })
          (final: prev: {
            enfield = final.callPackage ./assets/enfield/default.nix { };
          })
          msnap.overlays.default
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
            { nixpkgs.pkgs = pkgs; }
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.users.${user} = {
                imports = [
                  (import ./hosts/${hostName}/home.nix)
                  mangowm.hmModules.mango
                  zen-browser.homeModules.beta
                ];
              };
              home-manager.backupFileExtension = "backup";
              home-manager.extraSpecialArgs = {
                inherit
                  nvf
                  mangowm
                  msnap
                  firefox-addons
                  pi-flake
                  ;
              };
            }
          ];
        };
    in
    {
      nixosConfigurations = {
        RoundBox = mkHost { hostName = "RoundBox"; };
        Sakura = mkHost { hostName = "Sakura"; };
      };

      packages.${system} = {
        inherit (zen-browser.packages.${system}) default;
      };
    };
}
