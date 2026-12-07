{ config, lib, ... }:
{
  options.features.steam.enable = lib.mkEnableOption "Steam client";

  config = lib.mkIf config.features.steam.enable {
    outputs.nixos = import ./nixos.nix;
  };
}
