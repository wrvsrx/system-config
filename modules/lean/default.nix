{ config, lib, ... }:
{
  options.features.lean.enable = lib.mkEnableOption "Lean 4 toolchain";

  config = lib.mkIf config.features.lean.enable {
    outputs.homeManager = import ./home.nix;
  };
}
