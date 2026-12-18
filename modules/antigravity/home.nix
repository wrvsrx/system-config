{ remoteControlEnable }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = [ pkgs.antigravity-cli ];

  systemd.user.services.antigravity-cli-daemon = lib.mkIf remoteControlEnable {
    Unit = {
      Description = "Antigravity remote-control daemon";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${lib.getExe pkgs.antigravity-cli} remote-control serve";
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
