{
  stylixHomeModule,
  nixIndexHomeModule,
  defaultBase16Scheme,
}:
{ lib, ... }:
{
  _class = "system-config-profile";
  imports = [
    ./agent-rules/default.nix
    ./antigravity/default.nix
    ./blender/default.nix
    ./cli-utils/default.nix
    ./cpp/default.nix
    ./direnv/default.nix
    ./fish/default.nix
    ./fonts/default.nix
    ./git/default.nix
    ./haskell/default.nix
    ./helix/default.nix
    ./html-preview/default.nix
    ./json/default.nix
    ./lark-cli/default.nix
    ./latex/default.nix
    ./lean/default.nix
    ./lua/default.nix
    ./neovim/default.nix
    ./nix/default.nix
    (import ./nix-index/default.nix { inherit nixIndexHomeModule; })
    ./nvidia/default.nix
    ./pcsc/default.nix
    ./plumb/default.nix
    ./proxy/default.nix
    ./proxychains/default.nix
    ./python/default.nix
    ./rust/default.nix
    ./steam/default.nix
    ./systemd-boot/default.nix
    (import ./theme/default.nix { inherit stylixHomeModule defaultBase16Scheme; })
    ./usd/default.nix
    ./xdg/default.nix
    ./zellij/default.nix
  ];

  options.outputs = {
    nixos = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = "Import into a host's NixOS configuration.";
    };
    homeManager = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = "Import into a user's Home Manager configuration.";
    };
  };
}
