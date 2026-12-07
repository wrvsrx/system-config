{ open }:
{ ... }:
{
  # display driver
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    branch = "production";
    powerManagement.enable = true;
    modesetting.enable = true;
    inherit open;
  };
  boot.kernelParams = [ "nvidia-drm.fbdev=1" ];

  nix.settings.extra-system-features = [ "cuda" ];
  programs.nix-required-mounts = {
    enable = true;
    presets.nvidia-gpu.enable = true;
  };
}
