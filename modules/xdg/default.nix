{ config, lib, ... }:
let
  cfg = config.features.xdg;
in
{
  options.features.xdg = {
    enable = lib.mkEnableOption "XDG user directories and cache/history path relocation";
    extraUserDirs = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Additional XDG user directories (relative paths resolve under home.homeDirectory).";
    };
  };

  config = lib.mkIf cfg.enable {
    outputs.homeManager = import ./home.nix { inherit (cfg) extraUserDirs; };
  };
}
