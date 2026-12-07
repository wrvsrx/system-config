{ port }:
{ ... }:
{
  programs.proxychains = {
    enable = true;
    proxies = {
      local = {
        enable = true;
        type = "http";
        host = "127.0.0.1";
        inherit port;
      };
    };
  };
}
