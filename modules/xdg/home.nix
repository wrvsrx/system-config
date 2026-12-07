{ extraUserDirs }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [ file ];
  xdg.userDirs = {
    enable = true;
    setSessionVariables = false;
    music = null;
    publicShare = null;
    templates = null;
    videos = null;
    extraConfig = lib.mapAttrs (
      _: path: if lib.hasPrefix "/" path then path else "${config.home.homeDirectory}/${path}"
    ) extraUserDirs;
  };
  xdg.enable = true;
  home.sessionVariables = {
    HISTFILE = "${config.xdg.configHome}/bash/history";
    LESSHISTFILE = "${config.xdg.cacheHome}/less/history";
    CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
    XCOMPOSECACHE = "${config.xdg.cacheHome}/x11/xcompose";
  };
}
