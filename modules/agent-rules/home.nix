{
  gitWorktrees,
  nix,
  extraRules,
}:
{ lib, ... }:
let
  # Share global agent rules across Codex, Claude Code, DSH, and Antigravity.
  # Hermes reads global identity from mutable ~/.hermes/SOUL.md rather than a
  # separate global AGENTS.md, so leave it unmanaged here.
  ruleTargets = [
    ".codex/AGENTS.md"
    ".claude/CLAUDE.md"
    ".dsh/AGENTS.md"
    ".gemini/config/AGENTS.md"
  ];

  trimmedExtra = lib.strings.trim extraRules;
  sections = [
    (lib.strings.trim (builtins.readFile ./header.md))
  ]
  ++ lib.optional gitWorktrees (lib.strings.trim (builtins.readFile ./worktrees.md))
  ++ lib.optional nix (lib.strings.trim (builtins.readFile ./nix.md))
  ++ lib.optional (trimmedExtra != "") trimmedExtra;
  rulesText = lib.concatStringsSep "\n\n" sections + "\n";
in
{
  home.file = lib.genAttrs ruleTargets (_: {
    text = rulesText;
  });

  programs.git.ignores = lib.mkIf gitWorktrees [ ".worktrees/" ];
}
