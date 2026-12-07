{ port }:
{ ... }:
{
  networking.proxy.default = "http://127.0.0.1:${builtins.toString port}";
}
