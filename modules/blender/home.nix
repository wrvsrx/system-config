{ nvidiaEnable }:
{ pkgs, ... }:
{
  home.packages = [
    (if nvidiaEnable then pkgs.blender else pkgs.pkgsCuda.blender)
  ];
}
