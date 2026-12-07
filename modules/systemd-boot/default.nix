{ config, lib, ... }:
{
  options.features.systemd-boot.enable = lib.mkEnableOption "systemd-boot EFI boot loader";

  config = lib.mkIf config.features.systemd-boot.enable {
    outputs.nixos = import ./nixos.nix;
  };
}
