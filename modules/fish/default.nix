{ config, lib, ... }:
{
  options.features.fish.enable = lib.mkEnableOption "Fish shell, Tide prompt, fzf, and zoxide";

  config = lib.mkIf config.features.fish.enable {
    outputs.nixos = import ./nixos.nix;
    outputs.homeManager = import ./home.nix;
  };
}
