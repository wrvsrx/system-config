{
  stylixHomeModule,
  nixIndexHomeModule,
  defaultBase16Scheme,
}:
{ lib, ... }:
{
  key = "system-config-profiles";

  options.system-config.profiles = lib.mkOption {
    default = { };
    description = "Independent feature configurations producing NixOS and Home Manager modules.";
    type = lib.types.attrsOf (
      lib.types.submoduleWith {
        class = "system-config-profile";
        modules = [
          (import ./profile.nix {
            inherit stylixHomeModule nixIndexHomeModule defaultBase16Scheme;
          })
        ];
        shorthandOnlyDefinesConfig = false;
      }
    );
  };
}
