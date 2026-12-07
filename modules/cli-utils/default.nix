{ config, lib, ... }:
{
  options.features.cli-utils.enable = lib.mkEnableOption "common command-line utilities and shell aliases";

  config = lib.mkIf config.features.cli-utils.enable {
    outputs.homeManager = import ./home.nix;
  };
}
