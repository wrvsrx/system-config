{
  description = "Personal configuration modules";

  inputs = {
    nur-wrvsrx.url = "github:wrvsrx/nur-packages";
    nixpkgs.follows = "nur-wrvsrx/nixpkgs";
    flake-parts.follows = "nur-wrvsrx/flake-parts";
    home-manager = {
      url = "github:wrvsrx/home-manager/patched-master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:wrvsrx/stylix/patched-master";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.systems.follows = "nur-wrvsrx/flake-utils/systems";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tinted-schemes.follows = "stylix/tinted-schemes";
  };

  outputs =
    inputs:
    let
      defaultBase16Scheme = "${inputs.tinted-schemes}/base16/catppuccin-mocha.yaml";
      flakeModule = import ./modules/default.nix {
        stylixHomeModule = inputs.stylix.homeModules.stylix;
        nixIndexHomeModule = inputs.nix-index-database.homeModules.nix-index;
        inherit defaultBase16Scheme;
      };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ flakeModule ];
      flake = {
        flakeModules.default = flakeModule;
        theme = {
          base16Scheme = defaultBase16Scheme;
          paletteLicense = "${inputs.tinted-schemes}/LICENSE";
          inherit (inputs.stylix.inputs) base16;
        };
      };

      systems = [ "x86_64-linux" ];
      perSystem =
        { system, pkgs, ... }:
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;
            config.allowUnfree = true;
            overlays = [ inputs.nur-wrvsrx.overlays.default ];
          };
          legacyPackages = pkgs;
          packages.home-manager = inputs.home-manager.packages.${system}.home-manager;
          formatter = pkgs.nixfmt;
        };
    };
}
