{ config, lib, ... }:
{
  options.features.opencode.enable = lib.mkEnableOption "OpenCode CLI";

  config = lib.mkIf config.features.opencode.enable {
    outputs.homeManager = import ./home.nix;
  };
}
