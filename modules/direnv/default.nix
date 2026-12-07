{ config, lib, ... }:
{
  options.features.direnv.enable = lib.mkEnableOption "direnv and nix-direnv";

  config = lib.mkIf config.features.direnv.enable {
    outputs.homeManager = import ./home.nix;
  };
}
