{ pkgs, ... }:
let
  open = pkgs.writeShellScriptBin "open" "${pkgs.xdg-utils}/bin/xdg-open \"$@\"";
in
{
  programs = {
    bat.enable = true;
    yazi = {
      enable = true;
      shellWrapperName = "y";
    };
  };

  # command line utils
  home.packages = with pkgs; [
    # translate
    translate-shell

    # utility
    ripgrep
    pstree
    tree

    # 7zip
    p7zip

    # analysis code lines
    tokei

    # clipboard
    osc

    # json process
    jq

    graphviz

    xdg-user-dirs

    # video and image process
    ffmpeg
    imagemagick

    # monitor network speed
    bmon

    # find alternative
    fd

    open

    # allow modify secrets
    sops

    sshfs

    # lsusb
    usbutils

    rsync
  ];

  home.shellAliases = {
    tr = "trans";
    tz = "trans :zh";
    q = "exit";
    l = "ls --color=auto -alh";
  };
}
