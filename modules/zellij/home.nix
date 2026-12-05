{
  programs.zellij = {
    enable = true;
    settings = {
      mouse_mode = true;
      theme = "terminal";
    };
    extraConfig = builtins.readFile ./keybinds.kdl;
  };
}
