{ config, lib, ... }:
{
  options.features.usd.enable = lib.mkEnableOption "OpenUSD tools";

  config = lib.mkIf config.features.usd.enable {
    outputs.homeManager = import ./home.nix;
  };
}
