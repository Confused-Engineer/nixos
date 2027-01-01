# Intel iGPU video decode/encode (VA-API): intel-media-driver for Broadwell
# and newer, intel-vaapi-driver for the older generations.
{
  flake.modules.nixos.gpu-intel =
    { pkgs, ... }:
    {
      hardware.graphics.extraPackages = with pkgs; [
        intel-vaapi-driver
        intel-media-driver
      ];
    };
}
