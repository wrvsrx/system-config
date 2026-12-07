{
  host,
  port,
}:
{ ... }:
let
  url = "http://${host}:${builtins.toString port}";
in
{
  home.sessionVariables = {
    http_proxy = url;
    https_proxy = url;
  };
}
