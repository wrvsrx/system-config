{ nixIndexHomeModule }:
{
  imports = [ nixIndexHomeModule ];
  programs.nix-index.enable = true;
}
