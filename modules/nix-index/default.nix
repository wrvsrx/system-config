{ nixIndexHomeModule }:
{ config, lib, ... }:
{
  _class = "system-config-profile";

  options.features.nix-index.enable = lib.mkEnableOption "nix-index and prebuilt nix-index-database for nix-locate";

  config = lib.mkIf config.features.nix-index.enable {
    outputs.homeManager = import ./home.nix { inherit nixIndexHomeModule; };
  };
}
