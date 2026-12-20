{
  stylixHomeModule,
  base16Scheme,
  polarity,
  desktopEnable,
  cliTargets,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [ stylixHomeModule ];

  stylix = lib.mkMerge [
    {
      enable = true;
      autoEnable = false;
      # Temporary workaround while upstream Stylix still targets 26.11
      # (see https://github.com/nix-community/stylix/pull/2570).
      enableReleaseChecks = lib.mkIf (
        config.stylix.release == "26.11" && config.home.version.release == "27.05"
      ) false;
      inherit base16Scheme polarity;

      targets = {
        bat.enable = lib.mkDefault cliTargets.bat;
        fish.enable = lib.mkDefault cliTargets.fish;
        fzf.enable = lib.mkDefault cliTargets.fzf;
        helix.enable = lib.mkDefault cliTargets.helix;
        yazi.enable = lib.mkDefault cliTargets.yazi;
      };
    }
    (lib.mkIf desktopEnable {
      icons = {
        enable = true;
        package = pkgs.kdePackages.breeze-icons;
        dark = "breeze-dark";
        light = "Breeze";
      };
      cursor = {
        size = 16;
        name = "breeze_cursors";
        package = pkgs.kdePackages.breeze;
      };
      fonts = {
        serif = {
          package = pkgs.noto-fonts-cjk-serif-static;
          name = "Noto Serif CJK SC";
        };
        sansSerif = {
          package = pkgs.noto-fonts-cjk-sans-static;
          name = "Noto Sans CJK SC";
        };
        monospace = {
          package = pkgs.cascadia-code;
          name = "Cascadia Code";
        };
        emoji = {
          package = pkgs.noto-fonts-emoji;
          name = "Noto Emoji";
        };
      };

      targets = {
        qt.enable = lib.mkDefault true;
        gtk = {
          enable = lib.mkDefault true;
          # fix the problem that dialog buttons in gtk apps are always black
          # reference: https://github.com/nix-community/stylix/issues/1560
          extraCss = ''
            .dialog-action-area > .text-button {
              color: @dialog_fg_color;
            }
          '';
        };
        gnome.enable = lib.mkDefault true;
        kde.enable = lib.mkDefault true;
        waybar.enable = lib.mkDefault true;
        kitty = {
          enable = lib.mkDefault true;
          variant256Colors = true;
        };
        fcitx5.enable = lib.mkDefault true;
      };
    })
  ];

  assertions = [
    {
      assertion = config.stylix.release == "26.11";
      message = "Stylix release is now ${config.stylix.release}; remove the temporary stylix.enableReleaseChecks workaround.";
    }
  ];

  # TODO: check if there is a better way to fix warning
  home.pointerCursor.enable = lib.mkIf desktopEnable true;
}
