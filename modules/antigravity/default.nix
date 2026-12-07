{ config, lib, ... }:
let
  cfg = config.features.antigravity;
in
{
  options.features.antigravity = {
    enable = lib.mkEnableOption "the Antigravity CLI (agy)";
    remoteControl.enable = lib.mkEnableOption "the Antigravity remote-control daemon as a systemd user service";
  };

  config.outputs.homeManager = lib.mkMerge [
    (lib.mkIf (cfg.remoteControl.enable && !cfg.enable) {
      assertions = [
        {
          assertion = false;
          message = "features.antigravity.remoteControl.enable requires features.antigravity.enable.";
        }
      ];
    })
    (lib.mkIf cfg.enable (import ./home.nix { remoteControlEnable = cfg.remoteControl.enable; }))
  ];
}
