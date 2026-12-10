{
  port,
  idleTimeout,
  serviceEnable,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  htmlLivePreview = pkgs.writeShellScriptBin "html-live-preview" ''
    export HTML_LIVE_PREVIEW_PORT="''${HTML_LIVE_PREVIEW_PORT:-${toString port}}"
    export HTML_LIVE_PREVIEW_IDLE_TIMEOUT="''${HTML_LIVE_PREVIEW_IDLE_TIMEOUT:-${toString idleTimeout}}"
    exec ${pkgs.python3}/bin/python3 ${./html_live_preview.py} "$@"
  '';
  agentHomes = [
    ".codex"
    ".claude"
    ".dsh"
    ".gemini/config"
  ];
in
{
  home.packages = [ htmlLivePreview ];

  home.file = builtins.listToAttrs (
    map (agentHome: {
      name = "${agentHome}/skills/html-live-preview";
      value.source = ./skills/html-live-preview;
    }) agentHomes
  );

  systemd.user.services.html-live-preview = lib.mkIf serviceEnable {
    Unit = {
      Description = "Shared loopback HTML live-preview server for agent feedback";
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${lib.getExe htmlLivePreview} daemon --port ${toString port} --idle-timeout 0";
      WorkingDirectory = config.home.homeDirectory;
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "15s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
