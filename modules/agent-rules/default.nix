{ config, lib, ... }:
let
  cfg = config.features.agent-rules;
in
{
  options.features.agent-rules = {
    enable = lib.mkEnableOption "shared global agent rules across Codex, Claude Code, DSH, and Antigravity";
    gitWorktrees.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Include global Git worktree workflow rules and add `.worktrees/` to global Git ignores.";
    };
    nix.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Include global Nix v3 CLI, nix-locate, and /nix/store hygiene rules.";
    };
    extraRules = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Additional Markdown sections appended to the shared global agent rules file.";
    };
  };

  config = lib.mkIf cfg.enable {
    outputs.homeManager = import ./home.nix {
      gitWorktrees = cfg.gitWorktrees.enable;
      nix = cfg.nix.enable;
      inherit (cfg) extraRules;
    };
  };
}
