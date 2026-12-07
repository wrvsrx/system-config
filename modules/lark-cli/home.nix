{
  pkgs,
  lib,
  ...
}:
let
  # We only use lark-doc
  skills = [
    "lark-doc"
  ];
  # Every agent home that reads a `<home>/skills` root gets the same set.
  agentHomes = [
    ".codex"
    ".claude"
    ".dsh"
    ".gemini/config"
  ];
  skillFile = agentHome: name: {
    name = "${agentHome}/skills/${name}";
    value.source = "${pkgs.lark-cli.src}/skills/${name}";
  };
  skillFiles = builtins.listToAttrs (
    lib.concatMap (agentHome: map (skillFile agentHome) skills) agentHomes
  );
in
{
  home.packages = [ pkgs.lark-cli ];

  # Keep the CLI and its agent skills on the same nixpkgs package version.
  home.file = skillFiles;
}
