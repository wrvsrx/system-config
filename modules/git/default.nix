{ config, lib, ... }:
{
  options.features.git.enable = lib.mkEnableOption "Git, GitHub CLI, commit template, and shell aliases";

  config = lib.mkIf config.features.git.enable {
    outputs.homeManager = import ./home.nix;
  };
}
