{ config, lib, ... }:
{
  options.features.proxychains.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.features.proxy.enable;
    description = "Enable proxychains pointing at the configured local proxy.";
  };

  config = lib.mkIf config.features.proxychains.enable {
    outputs.nixos = import ./nixos.nix { inherit (config.features.proxy) port; };
  };
}
