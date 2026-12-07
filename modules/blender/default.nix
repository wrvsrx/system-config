{ config, lib, ... }:
{
  options.features.blender.enable = lib.mkEnableOption "Blender";

  config = lib.mkIf config.features.blender.enable {
    outputs.homeManager = import ./home.nix { nvidiaEnable = config.features.nvidia.enable; };
  };
}
