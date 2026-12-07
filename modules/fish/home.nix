{ pkgs, ... }:
let
  tide-config = pkgs.callPackage ./tide-config {
    tide-args = {
      style = "Lean";
      prompt_colors = "True color";
      show_time = "24-hour format";
      lean_prompt_height = "Two lines";
      prompt_connection = "Solid";
      prompt_connection_andor_frame_color = "Lightest";
      prompt_spacing = "Compact";
      icons = "Few icons";
      transient = "No";
    };
  };
in
{
  # enable fish would make generateCaches be true by default
  # we disable it to accelerate `nixos-rebuild`
  programs.man.generateCaches = false;
  programs = {
    fzf = {
      enable = true;
      historyWidget.command = "";
    };
    fish = {
      enable = true;
      functions = {
        zd_complete = ''
          set -l out (zoxide query -i)
          commandline -i "$out"
          # I don't know why it needs repainting, but it works.
          commandline -f repaint
        '';
      };
      interactiveShellInit = ''
        # vim keybindings
        fish_vi_key_bindings

        # ulimit
        ulimit -n 524288

        bind -M insert \ck zd_complete
      '';
      plugins = [
        { inherit (pkgs.fishPlugins.tide) name src; }
        {
          name = "tide-config";
          src = tide-config;
        }
      ];
    };
    bash = {
      enable = true;
      initExtra = ''
        if [ -z ''${NIX_GCROOT+x} ]; then exec fish; fi
      '';
    };
    zoxide.enable = true;
  };
}
