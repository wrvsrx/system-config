{ config, lib, ... }:
{
  options.features.helix.enable = lib.mkEnableOption "the Helix editor";

  config = lib.mkIf config.features.helix.enable {
    outputs.homeManager = import ./home.nix;
  };
}
