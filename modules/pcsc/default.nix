{ config, lib, ... }:
{
  options.features.pcsc.enable = lib.mkEnableOption "PC/SC smart card daemon and GnuPG scdaemon integration";

  config = lib.mkIf config.features.pcsc.enable {
    outputs.nixos = import ./nixos.nix;
    outputs.homeManager = import ./home.nix;
  };
}
