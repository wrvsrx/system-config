{ nvidiaEnable }:
{ pkgs, ... }:
{
  home.packages = [
    (if nvidiaEnable then pkgs.pkgsCuda.blender else pkgs.blender)
  ];
}
