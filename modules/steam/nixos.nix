{ pkgs, ... }:
{
  programs.steam = {
    enable = true;
    # https://github.com/YaLTeR/niri/wiki/Application-Issues#steam
    package = pkgs.steam.override {
      extraArgs = "-system-composer";
    };
  };
}
