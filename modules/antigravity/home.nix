{ remoteControlEnable }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  antigravityCli =
    if remoteControlEnable then
      pkgs.symlinkJoin {
        name = "antigravity-cli-file-token-${pkgs.antigravity-cli.version or "wrapped"}";
        paths = [ pkgs.antigravity-cli ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/agy \
            --set-default AGY_CLI_FORCE_FILE_TOKEN_STORAGE 1
        '';
        meta = pkgs.antigravity-cli.meta // {
          mainProgram = "agy";
        };
      }
    else
      pkgs.antigravity-cli;
in
{
  home.packages = [ antigravityCli ];

  systemd.user.services.antigravity-cli-daemon = lib.mkIf remoteControlEnable {
    Unit = {
      Description = "Antigravity remote-control daemon";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${lib.getExe antigravityCli} remote-control serve";
      WorkingDirectory = config.home.homeDirectory;
      Restart = "on-failure";
      RestartSec = "10s";
      RestartPreventExitStatus = 3;
      TimeoutStopSec = "30s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
