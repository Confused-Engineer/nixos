# g5-5587 — Dell G5 5587 (2018), i7 + GTX 1060 Optimus laptop.
# Pascal dGPU → closed driver (open = false) with PRIME offload against the
# Intel iGPU.
{ self, ... }:
{
  hosts.g5-5587.channel = "unstable";

  flake.modules.nixos.g5-5587 =
    { pkgs, ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        binary-cache
        home-manager
        david-desktop

        firefox
        steam
        controller-xbox
        gpu-nvidia
        boot
        de-cosmic
        gc
        settings-common
        settings-baseline
      ];

      custom = {
        gpu-nvidia = {
          open = false; # Pascal (GTX 1060) — open modules unsupported
          prime = {
            enable = true;
            # The values this host has always used (the old option defaults).
            # Typical for a G5 5587, not yet confirmed on the box: check with
            # `lspci | grep -E 'VGA|3D'` (00:02.0 -> "PCI:0:2:0").
            intelBusId = "PCI:0:2:0";
            nvidiaBusId = "PCI:1:0:0";
          };
        };

        boot = {
          loader = "systemd-boot";
        };
      };

      networking.hostName = "g5-5587";

      services.power-profiles-daemon.enable = true;
      powerManagement.enable = true;
      services.thermald.enable = true;

      hardware.graphics.extraPackages = with pkgs; [
        intel-vaapi-driver
        intel-media-driver
      ];
      boot.kernelPackages = pkgs.linuxPackages_zen;

      system.stateVersion = "26.05";
    };
}
