# laptop — Dell Latitude 5520 (11th-gen Tiger Lake i5-1135G7), COSMIC.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.laptop = inputs.nixpkgs-unstable.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.laptop ];
  };

  flake.modules.nixos.laptop =
    { pkgs, ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        binary-cache
        home-manager
        david-desktop
        inputs.nixos-hardware.nixosModules.dell-latitude-5520

        firefox
        # flatpak — currently off; to re-enable, import it and set:
        #   custom.flatpak = {
        #     update = true;
        #     desiredFlatpaks = [ "com.github.tchx84.Flatseal" "com.bambulab.BambuStudio" ];
        #   };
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
          nvidiaFix.hibernate = false;
        };

        boot = {
          fancy.enable = true;
          fancy.secureBoot = true;
          systemd = false;
        };
      };

      specialisation.lid-no-sleep = {
        inheritParentConfig = true;
        configuration = {
          services.logind.settings.Login = {
            HandleLidSwitchDocked = "ignore";
            HandleLidSwitchExternalPower = "ignore";
          };
        };
      };

      networking.hostName = "laptop";

      # Declarative Hermes gateway (see modules/apps/hermes-gateway.nix). No
      # linger here, unlike desktop: on battery the gateway only needs to run
      # while david is logged in, which is when the user manager is up anyway.
      home-manager.users.david.imports = [ self.modules.homeManager.hermes-gateway ];

      services.mullvad-vpn.enable = true;
      services.mullvad-vpn.gui.enable = true;
      programs.kdeconnect.enable = true;

      services.logind.settings.Login.HandleLidSwitch = "hibernate";
      services.power-profiles-daemon.enable = true;
      powerManagement.enable = true;

      # Battery/power optimizations for 11th-gen Tiger Lake (i5-1135G7)
      services.thermald.enable = true; # Intel thermal management daemon
      powerManagement.powertop.enable = true; # auto-tune USB/PCIe/SATA power at boot

      networking.networkmanager.wifi.powersave = true;

      boot.kernelParams = [
        "i915.enable_psr=1" # Panel Self Refresh — cuts display power draw
        "i915.enable_fbc=1" # Framebuffer Compression — reduces memory bandwidth
        "mem_sleep_default=deep" # Prefer S3 deep sleep over s2idle for suspend
      ];

      hardware.graphics.extraPackages = with pkgs; [
        intel-vaapi-driver
        intel-media-driver
      ];
      boot.kernelPackages = pkgs.linuxPackages_latest;

      networking.firewall = {
        allowedTCPPorts = [ 8080 ];
        allowedUDPPorts = [ 8080 ];
      };

      system.stateVersion = "25.11";
    };
}
