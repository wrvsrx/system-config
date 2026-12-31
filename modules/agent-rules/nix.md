## Nix

- Prefer modern Nix v3 CLI (`nix run`, `nix shell`, `nix develop`, `nix build`, `nix eval`, `nix flake`, `nix log`, `nix path-info`, `nix why-depends`, `nix store`); avoid legacy `nix-env`, `nix-shell`, `nix-build`, `nix-instantiate`, `nix-channel`, and `nix-prefetch-url` unless no v3 equivalent exists.
- Never scan, glob, or search `/nix/store` (e.g., `find /nix/store`, `ls /nix/store/*`, `rg /nix/store`) to locate binaries, shared libraries, or headers, and never invoke discovered `/nix/store/...` paths directly.
- To find which nixpkgs attribute provides a binary, `.so`, or file, use `nix-locate` when available (e.g., `nix-locate --minimal --whole-name --at-root /bin/<cmd>` or `nix-locate --minimal --whole-name <lib.so>`), then use the attribute via `nix run` / `nix shell` / `flake.nix` rather than a raw store path.
- When a command is missing from `PATH`, use the project's dev shell (`nix develop -c ...`) or an ephemeral flake package (`nix run nixpkgs#<pkg> -- ...` / `nix shell nixpkgs#<pkg> -c ...`).
- Only inspect a specific `/nix/store/...` path read-only for debugging when its exact path was already obtained from `command -v`/`readlink`, `nix build --print-out-paths`, `nix eval`, `nix path-info`, or service units; never hardcode store paths.
