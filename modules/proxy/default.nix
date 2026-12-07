{ config, lib, ... }:
let
  cfg = config.features.proxy;
in
{
  options.features.proxy = {
    enable = lib.mkEnableOption "system and user HTTP/HTTPS proxy settings";
    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Proxy host address.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 7895;
      description = "Proxy port.";
    };
  };

  config = lib.mkIf cfg.enable {
    outputs.nixos = import ./nixos.nix { inherit (cfg) port; };
    outputs.homeManager = import ./home.nix { inherit (cfg) host port; };
  };
}
