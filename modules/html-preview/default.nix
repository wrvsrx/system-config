{ config, lib, ... }:
let
  cfg = config.features.html-preview;
in
{
  options.features.html-preview = {
    enable = lib.mkEnableOption "the html-live-preview loopback server CLI and shared agent skill";
    port = lib.mkOption {
      type = lib.types.port;
      default = 18423;
      description = "Loopback TCP port for the shared html-live-preview server.";
    };
    idleTimeout = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 7200;
      description = "Seconds of inactivity before an on-demand html-live-preview daemon exits (0 disables idle shutdown).";
    };
    service.enable = lib.mkEnableOption "running html-live-preview as a persistent systemd user service";
  };

  config.outputs.homeManager = lib.mkMerge [
    (lib.mkIf (cfg.service.enable && !cfg.enable) {
      assertions = [
        {
          assertion = false;
          message = "features.html-preview.service.enable requires features.html-preview.enable.";
        }
      ];
    })
    (lib.mkIf cfg.enable (
      import ./home.nix {
        inherit (cfg) port idleTimeout;
        serviceEnable = cfg.service.enable;
      }
    ))
  ];
}
