{ ... }:
{
  programs.gpg.scdaemonSettings = {
    disable-ccid = true;
    # this line will cause gpg agent failed to remember the PIN
    # pcsc-shared = true;
  };
}
