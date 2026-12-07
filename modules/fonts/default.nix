{ config, lib, ... }:
{
  options.features.fonts.enable = lib.mkEnableOption "system font packages and fontconfig defaults";

  config = lib.mkIf config.features.fonts.enable {
    outputs.nixos = import ./nixos.nix;
  };
}
