{
  stylixHomeModule,
  defaultBase16Scheme,
}:
{ config, lib, ... }:
let
  cfg = config.features.theme;
in
{
  _class = "system-config-profile";

  options.features.theme = {
    enable = lib.mkEnableOption "Catppuccin Mocha Stylix base16 theme for CLI tools";
    base16Scheme = lib.mkOption {
      type = lib.types.path;
      default = defaultBase16Scheme;
      description = "Path to the base16 YAML scheme passed to Stylix.";
    };
    polarity = lib.mkOption {
      type = lib.types.enum [
        "dark"
        "light"
        "either"
      ];
      default = "dark";
      description = "Theme polarity passed to Stylix.";
    };
    desktop.enable = lib.mkEnableOption "desktop fonts, icons, cursor, and GUI toolkit Stylix targets";
  };

  config = lib.mkIf cfg.enable {
    outputs.homeManager = import ./home.nix {
      inherit stylixHomeModule;
      inherit (cfg) base16Scheme polarity;
      desktopEnable = cfg.desktop.enable;
      cliTargets = {
        bat = config.features.cli-utils.enable;
        yazi = config.features.cli-utils.enable;
        fish = config.features.fish.enable;
        fzf = config.features.fish.enable;
        helix = config.features.helix.enable;
      };
    };
  };
}
