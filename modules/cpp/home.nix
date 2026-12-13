{ pkgs, ... }:
{
  home.packages =
    let
      llvmPackages = pkgs.llvmPackages;
    in
    [
      llvmPackages.clang
      llvmPackages.clang-tools
      pkgs.gdb
    ];
}
