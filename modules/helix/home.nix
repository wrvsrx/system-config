{ lib, ... }:
{
  programs.helix = {
    enable = true;
    settings = {
      theme = lib.mkDefault "onedark";
      editor = {
        true-color = true;
        line-number = "relative";
        lsp.display-inlay-hints = true;
      };
    };
  };
}
