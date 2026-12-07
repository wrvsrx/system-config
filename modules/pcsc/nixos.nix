{ ... }:
{
  services.pcscd.enable = true;

  # sometimes a strange error will happen after xrdp/ssh is used to connect to the server
  #
  # The error:
  #
  # ❯ systemctl status pcscd.service
  # ● pcscd.service - PC/SC Smart Card Daemon
  #      Loaded: loaded (/etc/systemd/system/pcscd.service; linked; preset: ignored)
  #     Drop-In: /nix/store/y6cfh8y6psmdgy0z5z01yflxv8q3jzz4-system-units/pcscd.service.d
  #              └─overrides.conf
  #      Active: active (running) since Tue 2026-06-02 10:46:57 CST; 11s ago
  #  Invocation: 12e81a0fd2c8444f8c08b75399bb2b3b
  # TriggeredBy: ● pcscd.socket
  #        Docs: man:pcscd(8)
  #    Main PID: 162581 (pcscd)
  #          IP: 0B in, 0B out
  #          IO: 0B read, 0B written
  #       Tasks: 8 (limit: 38183)
  #      Memory: 2.1M (peak: 3.7M)
  #         CPU: 85ms
  #      CGroup: /system.slice/pcscd.service
  #              └─162581 /nix/store/9aqnmc9rk0xxf9346gc6jh6sl0lihyhc-pcsclite-with-polkit-2.4.1/bin/pcscd -f -x -c /nix/store/a72f2j7d8mb9c6qzvsyrfrpzd8h2f5yc-reader.conf
  #
  # Jun 02 10:46:57 dormitory systemd[1]: Started PC/SC Smart Card Daemon.
  # Jun 02 10:47:08 dormitory pcscd[162581]: 00000000 ../src/auth.c:166:IsClientAuthorized() Process 157688 (user: 1000) is NOT authorized for action: access_pcsc
  # Jun 02 10:47:08 dormitory pcscd[162581]: 00000179 ../src/winscard_svc.c:357:ContextThread() Rejected unauthorized PC/SC client
  #
  # add following line to fix it
  #
  # reference: https://github.com/NixOS/nixpkgs/issues/290926#issuecomment-3658072634
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.debian.pcsc-lite.access_card") {
        return polkit.Result.YES;
      }
    });

    polkit.addRule(function(action, subject) {
      if (action.id == "org.debian.pcsc-lite.access_pcsc") {
        return polkit.Result.YES;
      }
    });
  '';
}
