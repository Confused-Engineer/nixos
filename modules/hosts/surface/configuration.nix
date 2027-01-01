# surface — 2019 Surface Pro 7 (10th-gen Ice Lake, Intel UHD Graphics,
# touchscreen + pen), COSMIC. Mostly mirrors laptop/configuration.nix
# (Dell Latitude 5520); hardware-specific bits swapped for the Surface
# profile and this device's actual sensors/inputs.
#
# IMPORTANT -- the microsoft-surface-pro-intel nixos-hardware module pulls
# in a linux-surface PATCHED KERNEL (needed for touch/pen/cameras/wifi),
# fetched and compiled from source. There is no binary cache for it
# anywhere -- every rebuild that touches the kernel recompiles the whole
# thing locally (can take 1+ hour on modest hardware). Do NOT add this host
# to the CI build matrix (build.yml / flake-update.yml) without accounting
# for that, and NEVER build it on the `hermes` host (crashes its own
# gateway on far lighter builds than this -- see git history). Build/switch
# this one locally, on the Surface itself or another real machine.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.surface = inputs.nixpkgs-unstable.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.surface ];
  };

  flake.modules.nixos.surface =
    { pkgs, lib, ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        binary-cache
        home-manager
        inputs.nixos-hardware.nixosModules.microsoft-surface-pro-intel

        firefox
        steam
        controller-xbox
        boot
        de-cosmic
        gc
        settings-common
        settings-baseline
      ];

      custom = {
        firefox = {
          privacy = "strict";
          homepage = "https://hp.a5f.org/";
        };

        de-cosmic = {
          strip.enable = true;
          nvidiaFix.hibernate = false; # no discrete GPU on this device; harmless no-op
        };

        boot = {
          fancy.enable = true;
          fancy.secureBoot = false;
          systemd = false;
        };
      };

      # Tablet-mode convenience: ignore the lid/kickstand instead of
      # suspending when it's propped up as a standalone screen with the
      # Type Cover folded back or detached.
      specialisation.lid-no-sleep = {
        inheritParentConfig = true;
        configuration = {
          services.logind.settings.Login = {
            HandleLidSwitchDocked = "ignore";
            HandleLidSwitchExternalPower = "ignore";
          };
        };
      };

      networking.hostName = "surface";

      services.mullvad-vpn.enable = true;
      services.mullvad-vpn.gui.enable = true;
      programs.kdeconnect.enable = true;

      services.logind.settings.Login.HandleLidSwitch = "hibernate";
      services.power-profiles-daemon.enable = true;
      powerManagement.enable = true;
      powerManagement.powertop.enable = true; # auto-tune USB/PCIe/SATA power at boot

      # thermald is already enabled (with a Surface-specific thermal
      # profile) by the microsoft-surface-pro-intel module itself.
      # services.tlp stays off: the nixos-hardware module explicitly
      # defaults it to false (see its README) -- it conflicts with the
      # Surface-specific power/thermal handling.

      networking.networkmanager.wifi.powersave = true;

      # i915.enable_psr/fbc, mem_sleep_default=deep: the surface module
      # already sets mem_sleep_default=deep (mkDefault) for S0ix Modern
      # Standby; the PSR/FBC display power params are specific to the
      # same Intel integrated graphics laptop.nix uses them for, so kept
      # here too.
      boot.kernelParams = [
        "i915.enable_psr=1"
        "i915.enable_fbc=1"
      ];

      hardware.graphics.extraPackages = with pkgs; [
        intel-vaapi-driver
        intel-media-driver
      ];

      # Touchscreen (IPTS), the accelerometer-driven auto-rotation sensor
      # (hardware.sensor.iio), surface-control, and the Surface's own
      # thermald profile are all already enabled by default inside the
      # microsoft-surface-pro-intel module imported above -- nothing
      # extra needed here for those. boot.kernelPackages is also already
      # set by that module (the patched kernel described up top), so it's
      # deliberately NOT set again here the way laptop.nix sets
      # linuxPackages_latest.
      #
      # "stable" (currently 7.3.1) over the module's default "longterm"
      # (6.18.60): both are linux-surface's own curated patch sets, not
      # vanilla kernel.org, so this isn't the usual LTS-vs-latest
      # tradeoff. "stable" gets newer i915 (Intel graphics) improvements
      # sooner -- this device has no discrete GPU to fall back on -- plus
      # general scheduler/power-management work and earlier security
      # fixes. The cost: linux-surface has to rebase their Surface-
      # specific patches (touch/pen/cameras/SAM) against every new
      # mainline stable point release, so "stable" patches have had less
      # soak time than "longterm"'s. Worth it here given a general
      # preference for staying current (zen/latest elsewhere).
      hardware.microsoft-surface.kernelVersion = "stable";

      # No system.autoUpgrade on this host (deliberately, unlike e.g. the
      # hermes host) -- an unattended timer rebuilding this config would
      # mean an unattended kernel recompile (1+ hour, no binary cache)
      # firing on the laptop itself instead of a dedicated builder.
      # Rebuilds here are always a manual `nixos-rebuild`. settings-baseline
      # turns the weekly upgrade on for every workstation, so force it off.
      system.autoUpgrade.enable = lib.mkForce false;

      networking.firewall = {
        allowedTCPPorts = [ 8080 ];
        allowedUDPPorts = [ 8080 ];
      };

      # Matches what was actually used at first install.
      system.stateVersion = "26.05";
    };
}
