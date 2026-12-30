{ ... }:
{
  programs = {
    git = {
      enable = true;
      lfs.enable = true;
      ignores = [
        "**/.claude/settings.local.json"
      ];
      settings = {
        pull.rebase = true;
        commit.template = "${./message}";
        core.quotepath = false;
        init.defaultBranch = "main";
      };
    };
    gh.enable = true;
  };

  home.shellAliases = {
    gst = "git status";
    gl = "git pull";
    gp = "git push";
    ga = "git add";
    gc = "git commit";
    glg = "git log --stat";
    gd = "git diff";
    gck = "git checkout";
    gm = "git merge";
    gb = "git branch";
  };
}
