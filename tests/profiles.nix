# Evaluate with the flake's pinned lib, package set, flakeModule, and Home Manager library.
{
  lib,
  pkgs,
  home-manager,
  flakeModule,
}:
let
  languages = [
    "cpp"
    "haskell"
    "json"
    "latex"
    "lean"
    "lua"
    "nix"
    "plumb"
    "python"
  ];
  languageFeatures = lib.genAttrs languages (_: {
    enable = true;
  });
  profiles =
    (lib.evalModules {
      modules = [
        flakeModule
        {
          system-config.profiles = {
            empty = { };
            rust.features.rust.enable = true;
            editor.features.neovim.enable = true;
            development = {
              imports = [
                { features.rust.enable = lib.mkDefault true; }
                { features.neovim.lspConfig = lib.mkBefore "-- before-rust"; }
              ];
              features.neovim = {
                enable = true;
                lspConfig = lib.mkAfter "-- after-rust";
              };
            };
            languages.features = languageFeatures;
            languagesEditor.features = languageFeatures // {
              neovim.enable = true;
            };
            overridden = {
              imports = [ { features.rust.enable = lib.mkDefault true; } ];
              features.rust.enable = false;
            };
            helixUnthemed.features.helix.enable = true;
            agentRulesNoWorktrees.features.agent-rules = {
              enable = true;
              gitWorktrees.enable = false;
              nix.enable = false;
            };
            htmlPreviewService.features.html-preview = {
              enable = true;
              port = 19423;
              idleTimeout = 1800;
              service.enable = true;
            };
            antigravityRemoteControl.features.antigravity = {
              enable = true;
              remoteControl.enable = true;
            };
            cliThemed.features = {
              agent-rules = {
                enable = true;
                extraRules = ''
                  ## Custom Section

                  - Example rule.
                '';
              };
              antigravity.enable = true;
              cli-utils.enable = true;
              direnv.enable = true;
              fish.enable = true;
              git.enable = true;
              helix.enable = true;
              html-preview.enable = true;
              lark-cli.enable = true;
              nix-index.enable = true;
              pcsc.enable = true;
              proxy.enable = true;
              theme.enable = true;
              usd.enable = true;
              xdg = {
                enable = true;
                extraUserDirs.SYNC = "Syncthing";
              };
            };
            desktopThemed.features.theme = {
              enable = true;
              desktop.enable = true;
            };
            blenderNoNvidia.features.blender.enable = true;
            nixosAll.features = {
              blender.enable = true;
              fish.enable = true;
              fonts.enable = true;
              nvidia = {
                enable = true;
                open = true;
              };
              pcsc.enable = true;
              proxy.enable = true;
              steam.enable = true;
              systemd-boot.enable = true;
            };
          };
        }
      ];
    }).config.system-config.profiles;

  homes = lib.mapAttrs (
    _: profile:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        profile.outputs.homeManager
        {
          home.username = "test";
          home.homeDirectory = "/home/test";
          home.stateVersion = "25.11";
          xdg.cacheHome = "/home/test/custom-cache";
        }
      ];
    }).config
  ) profiles;

  rustLua = "vim.lsp.enable('rust_analyzer')";
  lspPlugin =
    home:
    lib.findFirst (
      plugin: (plugin.plugin.pname or "") == "nvim-lspconfig"
    ) (throw "nvim-lspconfig plugin missing") home.programs.neovim.plugins;
  containsRust = home: builtins.elem pkgs.rustc home.home.packages;
  agentHomes = [
    ".codex"
    ".claude"
    ".dsh"
    ".gemini/config"
  ];
  ruleTargets = [
    ".codex/AGENTS.md"
    ".claude/CLAUDE.md"
    ".dsh/AGENTS.md"
    ".gemini/config/AGENTS.md"
  ];
  tests = {
    emptyInstallsNeither = !homes.empty.programs.neovim.enable && !containsRust homes.empty;
    rustDoesNotEnableEditor = containsRust homes.rust && !homes.rust.programs.neovim.enable;
    editorDoesNotInstallRust = homes.editor.programs.neovim.enable && !containsRust homes.editor;
    profilesAreIsolated = profiles.editor.features.neovim.lspConfig == "";
    defaultsCanBeOverridden = !containsRust homes.overridden;
    developmentEnablesBoth = containsRust homes.development && homes.development.programs.neovim.enable;
    extensionsMergeInOrder = lib.hasInfix "-- before-rust\n${rustLua}\n\n-- after-rust" profiles.development.features.neovim.lspConfig;
    extensionRunsInPlugin = lib.hasInfix rustLua (lspPlugin homes.development).config;
    editorHasNoRustExtension = !lib.hasInfix rustLua (lspPlugin homes.editor).config;
    cacheUsesTargetHome =
      homes.rust.home.sessionVariables.SCCACHE_DIR == "/home/test/custom-cache/sccache";
    wrapperUsesTargetPackages =
      homes.rust.home.sessionVariables.RUSTC_WRAPPER == "${pkgs.sccache}/bin/sccache";
    skillsPreserved = builtins.all (
      agentHome:
      builtins.pathExists (
        homes.rust.home.file."${agentHome}/skills/rust-worktree-sccache".source + "/SKILL.md"
      )
    ) agentHomes;
    noLegacyOptions = builtins.all (home: !(home ? my_config)) (builtins.attrValues homes);
    languagesDoNotEnableEditor =
      !homes.languages.programs.neovim.enable
      && builtins.elem pkgs.texlab homes.languages.home.packages
      && builtins.elem pkgs.leanPackages.lean4 homes.languages.home.packages;
    languageExtensionsRunInPlugin =
      builtins.all (lua: lib.hasInfix lua (lspPlugin homes.languagesEditor).config)
        [
          "vim.lsp.enable('clangd')"
          "vim.lsp.enable('hls')"
          "vim.lsp.enable('jsonls')"
          "vim.lsp.enable('texlab')"
          "vim.lsp.enable('lua_ls')"
          "vim.lsp.enable('nil_ls')"
          "require('plumb').setup"
          "vim.lsp.enable('basedpyright')"
        ];
    plumbPluginFollowsEditor =
      let
        hasPlumb =
          home: builtins.any (p: (p.plugin or p) == pkgs.vimPlugins.plumb-nvim) home.programs.neovim.plugins;
      in
      hasPlumb homes.languagesEditor && !hasPlumb homes.languages;
    languageFilesUseTargetHome =
      homes.languages.home.sessionVariables.PYTHONSTARTUP == "/home/test/custom-cache/python/pythonrc"
      && homes.languages.xdg.configFile ? "cabal/config"
      && builtins.all (
        agentHome: homes.languages.home.file ? "${agentHome}/skills/plumb-markup"
      ) agentHomes;
    helixDefaultsWithoutTheme =
      homes.helixUnthemed.programs.helix.settings.theme == "onedark" && !(homes.helixUnthemed ? stylix);
    cliThemeConfiguresCliTargetsOnly =
      let
        h = homes.cliThemed;
      in
      h.stylix.enable
      && !h.stylix.autoEnable
      && h.stylix.polarity == "dark"
      && h.stylix.targets.bat.enable
      && !h.stylix.targets.fish.enable
      && !lib.hasInfix "base16-" h.programs.fish.interactiveShellInit
      && h.stylix.targets.fzf.enable
      && h.stylix.targets.helix.enable
      && h.stylix.targets.yazi.enable
      && h.programs.bat.config.theme == "base16-stylix"
      && h.programs.helix.settings.theme == "stylix"
      && h.programs.fzf.colors != { }
      && !h.stylix.icons.enable
      && !h.stylix.targets.gtk.enable
      && !h.stylix.targets.qt.enable
      && !h.stylix.targets.kde.enable
      && !h.stylix.targets.waybar.enable
      && !h.stylix.targets.kitty.enable
      && !h.home.pointerCursor.enable;
    desktopThemeEnablesDesktopTargetsOnly =
      let
        h = homes.desktopThemed;
      in
      h.stylix.enable
      && h.stylix.icons.enable
      && h.stylix.targets.gtk.enable
      && h.stylix.targets.qt.enable
      && h.stylix.targets.kitty.enable
      && h.home.pointerCursor.enable
      && !h.stylix.targets.bat.enable
      && !h.stylix.targets.fish.enable
      && !h.stylix.targets.helix.enable;
    cliFeaturesWireExpectedConfig =
      let
        h = homes.cliThemed;
      in
      h.programs.direnv.enable
      && h.programs.fish.enable
      && h.programs.git.enable
      && h.programs.git.lfs.enable
      && h.programs.git.settings.pull.rebase
      && h.programs.git.settings.core.quotepath == false
      && h.programs.git.settings.init.defaultBranch == "main"
      && builtins.pathExists h.programs.git.settings.commit.template
      && builtins.elem "**/.claude/settings.local.json" h.programs.git.ignores
      && h.programs.gh.enable
      && h.home.shellAliases.gst == "git status"
      && h.home.shellAliases.gck == "git checkout"
      && !homes.empty.programs.git.enable
      && !homes.empty.programs.gh.enable
      && !(homes.empty.home.shellAliases ? gst)
      && h.programs.zoxide.enable
      && h.xdg.userDirs.extraConfig.SYNC == "/home/test/Syncthing"
      && h.home.sessionVariables.http_proxy == "http://127.0.0.1:7895"
      && builtins.elem pkgs.antigravity-cli h.home.packages
      && builtins.elem pkgs.openusd h.home.packages
      && h.programs.nix-index.enable
      && !homes.empty.programs.nix-index.enable
      && builtins.all (agentHome: h.home.file ? "${agentHome}/skills/lark-doc") agentHomes;
    htmlPreviewWiresCliSkillAndService =
      let
        h = homes.cliThemed;
        svc = homes.htmlPreviewService;
        hasCli = home: builtins.any (p: (p.name or "") == "html-live-preview") home.home.packages;
      in
      hasCli h
      && !hasCli homes.empty
      && builtins.all (
        agentHome:
        builtins.pathExists (h.home.file."${agentHome}/skills/html-live-preview".source + "/SKILL.md")
      ) agentHomes
      && builtins.all (
        agentHome: !(homes.empty.home.file ? "${agentHome}/skills/html-live-preview")
      ) agentHomes
      && !(h.systemd.user.services ? html-live-preview)
      && hasCli svc
      && svc.systemd.user.services ? html-live-preview
      && builtins.any (lib.hasInfix "--port 19423 --idle-timeout 0") (
        lib.toList svc.systemd.user.services.html-live-preview.Service.ExecStart
      );
    antigravityRemoteControlWiresDaemon =
      let
        h = homes.cliThemed;
        rc = homes.antigravityRemoteControl;
      in
      !(h.systemd.user.services ? antigravity-cli-daemon)
      && rc.systemd.user.services ? antigravity-cli-daemon
      && builtins.elem pkgs.antigravity-cli rc.home.packages
      && builtins.elem "${lib.getExe pkgs.antigravity-cli} remote-control serve" (
        lib.toList rc.systemd.user.services.antigravity-cli-daemon.Service.ExecStart
      );
    agentRulesWriteSharedFilesAndExtra =
      let
        h = homes.cliThemed;
        noWt = homes.agentRulesNoWorktrees;
      in
      builtins.all (
        target:
        h.home.file ? ${target}
        && lib.hasInfix "# Global Agent Rules" h.home.file.${target}.text
        && lib.hasInfix "## Git Worktrees" h.home.file.${target}.text
        && lib.hasInfix "## Nix" h.home.file.${target}.text
        && lib.hasInfix "nix-locate" h.home.file.${target}.text
        && lib.hasInfix "## Custom Section" h.home.file.${target}.text
      ) ruleTargets
      && builtins.elem ".worktrees/" h.programs.git.ignores
      && builtins.all (
        target:
        noWt.home.file ? ${target}
        && lib.hasInfix "# Global Agent Rules" noWt.home.file.${target}.text
        && !lib.hasInfix "## Git Worktrees" noWt.home.file.${target}.text
        && !lib.hasInfix "## Nix" noWt.home.file.${target}.text
      ) ruleTargets
      && !builtins.elem ".worktrees/" noWt.programs.git.ignores
      && builtins.all (target: !(homes.empty.home.file ? ${target})) ruleTargets;
    generatedNixosModuleWorks =
      (lib.evalModules {
        modules = [ profiles.development.outputs.nixos ];
      }).config == { };
    blenderFollowsNvidia =
      builtins.elem pkgs.pkgsCuda.blender homes.nixosAll.home.packages
      && !builtins.elem pkgs.blender homes.nixosAll.home.packages
      && builtins.elem pkgs.blender homes.blenderNoNvidia.home.packages
      && !builtins.elem pkgs.pkgsCuda.blender homes.blenderNoNvidia.home.packages;
    nixosFeaturesEvaluate =
      let
        sys =
          (lib.nixosSystem {
            system = pkgs.stdenv.hostPlatform.system;
            modules = [
              profiles.nixosAll.outputs.nixos
              {
                nixpkgs.pkgs = pkgs;
                fileSystems."/".device = "none";
                system.stateVersion = "25.11";
              }
            ];
          }).config;
      in
      sys.services.pcscd.enable
      && sys.programs.proxychains.enable
      && sys.networking.proxy.default == "http://127.0.0.1:7895"
      && sys.programs.steam.enable
      && sys.boot.loader.systemd-boot.enable
      && sys.hardware.nvidia.open
      && builtins.elem "/share/fish" sys.environment.pathsToLink;
  };
in
lib.mapAttrs (name: passed: if passed then true else throw "Profile test failed: ${name}") tests
