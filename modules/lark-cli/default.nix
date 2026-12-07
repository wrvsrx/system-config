{ config, lib, ... }:
{
  options.features.lark-cli.enable = lib.mkEnableOption "Lark CLI and its agent skills";

  config = lib.mkIf config.features.lark-cli.enable {
    outputs.homeManager = import ./home.nix;
  };
}
