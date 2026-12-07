{ pkgs, ... }:
{
  home.packages = [ pkgs.leanPackages.lean4 ];
}
