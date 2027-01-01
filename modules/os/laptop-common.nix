# What the battery-powered workstations (laptop, surface) share: lid and
# power handling, Intel display power saving, and the same remote-access
# apps. Hardware specifics (thermald, sleep mode, kernel) stay on the host.
{
  flake.modules.nixos.laptop-common = {
    # Boot-menu entry that ignores the lid/kickstand when docked or on AC,
    # e.g. clamshell with an external screen, or the Surface propped up as
    # a standalone screen with the Type Cover folded back.
    specialisation.lid-no-sleep = {
      inheritParentConfig = true;
      configuration = {
        services.logind.settings.Login = {
          HandleLidSwitchDocked = "ignore";
          HandleLidSwitchExternalPower = "ignore";
        };
      };
    };

    services.logind.settings.Login.HandleLidSwitch = "hibernate";
    services.power-profiles-daemon.enable = true;
    powerManagement.enable = true;
    powerManagement.powertop.enable = true; # auto-tune USB/PCIe/SATA power at boot
    networking.networkmanager.wifi.powersave = true;

    boot.kernelParams = [
      "i915.enable_psr=1" # Panel Self Refresh — cuts display power draw
      "i915.enable_fbc=1" # Framebuffer Compression — reduces memory bandwidth
    ];

    services.mullvad-vpn.enable = true;
    services.mullvad-vpn.gui.enable = true;
    programs.kdeconnect.enable = true;

    networking.firewall = {
      allowedTCPPorts = [ 8080 ];
      allowedUDPPorts = [ 8080 ];
    };
  };
}
