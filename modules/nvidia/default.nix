{ config, lib, ... }:
let
  cfg = config.features.nvidia;
in
{
  options.features.nvidia = {
    enable = lib.mkEnableOption "NVIDIA GPU driver and CUDA support";
    open = lib.mkOption {
      type = lib.types.bool;
      description = "Use the open-source NVIDIA kernel module.";
    };
  };

  config = lib.mkIf cfg.enable {
    outputs.nixos = import ./nixos.nix { inherit (cfg) open; };
  };
}
