# system-config

A typed feature configuration layer hosted by flake-parts. Each independent profile takes a feature attrset and produces NixOS and Home Manager modules. No secrets, user identities, or machine hardware are included.

## Configure a profile and consume its outputs

```nix
outputs = inputs:
  inputs.flake-parts.lib.mkFlake { inherit inputs; }
    ({ config, ... }: {
      imports = [ inputs.system-config.flakeModules.default ];
      systems = [ "x86_64-linux" ];

      system-config.profiles = {
        development.features = {
          neovim.enable = true;
          rust.enable = true;
          zellij.enable = true;
          python.enable = true;
        };
        minimal = { };
      };

      flake.nixosConfigurations.example =
        let profile = config.system-config.profiles.development.outputs;
        in inputs.nixpkgs.lib.nixosSystem {
          modules = [
            ./configuration.nix
            profile.nixos
            inputs.home-manager.nixosModules.home-manager
            {
              home-manager.users.alice.imports = [
                profile.homeManager
              ];
            }
          ];
        };
    });
```

`configuration.nix` supplies the host platform, hardware, user account, package set, and state versions. The Home Manager user also needs its normal identity/state-version settings.

Importing `flakeModules.default` declares the profile container. Each named profile has its own module evaluation and defaults all features to disabled. The outputs are deferred modules, not evaluated NixOS systems or HM activation packages. Hosts consume them using `imports`; this profile layer does not automatically create users or wire HM into NixOS. All current features contribute to HM; the NixOS output is empty until system features are added.

Profiles support normal module composition and priorities:

```nix
system-config.profiles.work = {
  imports = [ ./profiles/common-development.nix ];
  features.rust.enable = false;
};
```

The imported file can set `features.rust.enable = lib.mkDefault true`. Reuse profile module definitions across instances rather than copying evaluated outputs and trying to change their captured parameters. Modules in this layer have class `system-config-profile`, distinct from flake-parts, NixOS, and HM modules.

## Features and their integration

### Theme
- `features.theme.enable`: Catppuccin Mocha base16 theme via Stylix (`autoEnable = false`, dark polarity). Automatically themes enabled CLI tools (`bat`, `fzf`, `helix`, `yazi`) without pulling desktop packages, icons, or fonts — suitable for headless servers and SSH environments. Fish is intentionally left on its default ANSI theme so it inherits the terminal's Catppuccin Mocha palette cleanly.
- `features.theme.desktop.enable`: extends `features.theme` with desktop fonts (Noto CJK, Cascadia Code, Noto Emoji), Breeze icons/cursor, and GUI targets (`gtk`, `qt`, `gnome`, `kde`, `kitty`, `waybar`, `fcitx5`).
- The flake also exports `theme = { base16Scheme, paletteLicense, base16 }` so downstream consumers (such as Windows Terminal DSC) can share the same base16 palette.

### Editors, Shell, and CLI Tools
- `features.neovim.enable`: personal editor configuration, plugins, keybindings, and Lua assets.
- `features.neovim.lspConfig`: mergeable Lua text executed inside the nvim-lspconfig plugin configuration after common LSP setup. Contributions use standard `mkBefore`/`mkAfter` ordering within this option.
- `features.helix.enable`: Helix editor configuration (defaults to `onedark`, switches to Stylix base16 when `features.theme.enable` is set).
- `features.zellij.enable`: Zellij terminal multiplexer with dynamic terminal theme and custom keybindings.
- `features.fish.enable`: Fish shell with vi keybindings, bundled Tide prompt, fzf, zoxide, bash-to-fish handoff, and NixOS `/share/fish` linking.
- `features.git.enable`: Git with LFS, rebase-on-pull, `main` default branch, Conventional Commits template, GitHub CLI (`gh`), and Git shell aliases (`gst`, `gl`, `gp`, etc.). No user identity or credentials are included.
- `features.cli-utils.enable`: common CLI utilities (`bat`, `yazi`, `ripgrep`, `fd`, `jq`, `sops`, `tokei`, `osc`, `ffmpeg`, `imagemagick`, `rsync`, etc.) and shell aliases.
- `features.direnv.enable`: `direnv` and `nix-direnv`.
- `features.nix-index.enable`: `nix-index` with prebuilt `nix-index-database` for `nix-locate`.
- `features.xdg.enable`: XDG user directories (`features.xdg.extraUserDirs`) and cache/history path relocation.
- `features.agent-rules.enable`: shared global agent rules (`AGENTS.md` / `CLAUDE.md`) for Codex, Claude, dsh, and Antigravity. Includes Git worktree workflow rules with `.worktrees/` global Git ignore (`features.agent-rules.gitWorktrees.enable`) and Nix v3 CLI / `nix-locate` / `/nix/store` hygiene rules (`features.agent-rules.nix.enable`) by default, and accepts mergeable `features.agent-rules.extraRules` Markdown sections.
- `features.antigravity.enable`: Antigravity CLI (`agy`) and optional `remoteControl.enable` systemd user daemon.
- `features.html-preview.enable`: shared loopback `html-live-preview` server CLI (SSE live reload, HTTP Range streaming, multi-preview dashboard on `127.0.0.1`, configurable `port`, `idleTimeout`, and optional `service.enable` systemd user daemon) and the `html-live-preview` agent skill for Codex, Claude, dsh, and Antigravity.
- `features.lark-cli.enable`: `lark-cli` and its matching `lark-doc` agent skill for Codex, Claude, dsh, and Antigravity.

### Languages and Toolchains
- `features.rust.enable`: Cargo, rustc, rust-analyzer, sccache, cache environment variables, and the rust-worktree-sccache skill for Codex, Claude, dsh, and Antigravity.
- `features.cpp.enable`: LLVM clang and clang-tools, gdb, clangd, and Meson formatting through efm.
- `features.haskell.enable`: GHC with common libraries, haskell-language-server using fourmolu, and an XDG-relocated cabal config.
- `features.json.enable`: vscode-json-languageserver.
- `features.latex.enable`: texlab.
- `features.lean.enable`: Lean 4 toolchain.
- `features.lua.enable`: lua-language-server.
- `features.nix.enable`: nil with nixfmt formatting.
- `features.plumb.enable`: the plumb CLI, the plumb-markup skill for Codex, Claude, dsh, and Antigravity, and plumb.nvim with Snacks pickers when Neovim is selected.
- `features.python.enable`: Python with common libraries, basedpyright, ruff (formatting only), and an XDG-relocated history startup file.
- `features.usd.enable`: OpenUSD tools.
- `features.blender.enable`: Blender (selects `pkgsCuda.blender` when `features.nvidia.enable` is true).

### NixOS / System Features
- `features.fonts.enable`: Noto CJK, Noto Emoji, Cascadia Code, Nerd Fonts symbols, and fontconfig defaults.
- `features.nvidia.enable`: NVIDIA production driver, modesetting, power management, and `nix-required-mounts` CUDA preset (`features.nvidia.open`).
- `features.pcsc.enable`: `pcscd` with polkit rules and GnuPG `disable-ccid`.
- `features.proxy.enable` / `features.proxychains.enable`: local HTTP/HTTPS proxy settings (`host`, `port`) for NixOS and Home Manager.
- `features.steam.enable`: Steam with niri `-system-composer` compatibility.
- `features.systemd-boot.enable`: `systemd-boot` EFI boot loader.

Each language feature contributes its LSP setup to the profile's Neovim extension; Rust, for example, contributes `vim.lsp.enable('rust_analyzer')`. Neovim consumes these only when enabled in that profile. A language alone does not enable the editor; Neovim alone does not install any language. Plumb also adds plumb.nvim to the editor's plugins only when Neovim is selected in the same profile. No feature reads `osConfig` or mirrors NixOS feature options into HM.

All feature definitions are loaded before evaluating feature conditions. Their contributions are guarded with `mkIf`; do not select `imports` using `config` from that same evaluation.

Packages and runtime paths are resolved inside the generated HM module using the consuming environment's `pkgs` and `config.xdg.cacheHome`. Profile Lua text is platform-independent; package-dependent future extensions should defer rendering until the target package set is available.

Zellij is selected independently with `features.zellij.enable`; it preserves the mouse setting and custom keybindings from sync. Enable it alongside Neovim when using Sidekick's Zellij backend.

## Migration boundary

The former `flake.modules.homeManager.neovim` selection interface is replaced by profiles. Earlier `homeManagerModules` and `nixosModules.nixos-options` interfaces remain removed.

The temporary HM option `my_config.neovim.lspConfig` has been removed now that the language modules from `sync` are profile features. Contribute LSP setup through `features.neovim.lspConfig` inside profiles. There are no HM or NixOS language feature switches.

## Packages and external tools

The consuming environment must supply the patched nixpkgs and public `nur-packages` overlay, including Plumb, plumb.nvim, and Djot Treesitter grammars. Selecting a feature does not replace its package set.

This flake retains `legacyPackages.x86_64-linux`, `packages.x86_64-linux.home-manager`, and `formatter.x86_64-linux`. Sidekick expects `codex-wrapper` and Zellij on PATH; Pandoc conversion expects Pandoc. These tools remain the consumer's responsibility.

## Validation

The profile tests evaluate real HM configurations for empty, Rust-only, editor-only, combined, languages-only, languages-with-editor, and overridden profiles. They check isolation, extension ordering and placement, target paths, and skill installation without building or activating a system:

```sh
nix eval --impure --json --expr '
  let f = builtins.getFlake (toString ./.);
  in import ./tests/profiles.nix {
    lib = f.inputs.nixpkgs.lib;
    pkgs = f.legacyPackages.x86_64-linux;
    home-manager = f.inputs.home-manager;
    flakeModule = f.flakeModules.default;
  }'
```

## Integration with sync

`sync` imports `github:wrvsrx/system-config` and follows `system-config`'s shared base inputs (`nur-wrvsrx`, `nixpkgs`, `flake-parts`, `home-manager`), making `system-config/flake.lock` the single source of truth for shared base inputs across `sync` and standalone consumers (such as devboxes). `sync` selects `development` for its four daily configurations and an empty `minimal` profile for the server and ISOs. Publish changes here first, then run `nix flake update system-config` in `sync`.

For local development, temporarily override the input with `path:/home/wrvsrx/Documents/system-config`. Restore the GitHub reference and update that input after publishing.
