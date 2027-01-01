# laptop — Dell Latitude 5520 (11th-gen Tiger Lake i5-1135G7), COSMIC.
{ inputs, self, ... }:
{
  hosts.laptop.channel = "unstable";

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
        gpu-intel
        boot
        de-cosmic
        gc
        laptop-common
        settings-common
        settings-baseline
      ];

      custom = {
        boot = {
          loader = "limine";
          secureBoot = true;
        };
      };

      networking.hostName = "laptop";

      # Declarative Hermes gateway (see modules/apps/hermes-gateway.nix). No
      # linger here, unlike desktop: on battery the gateway only needs to run
      # while david is logged in, which is when the user manager is up anyway.
      home-manager.users.david.imports = [ self.modules.homeManager.hermes-gateway ];

      # Battery/power optimizations for 11th-gen Tiger Lake (i5-1135G7)
      services.thermald.enable = true; # Intel thermal management daemon

      # laptop-common carries the i915 power-saving params.
      boot.kernelParams = [
        "mem_sleep_default=deep" # Prefer S3 deep sleep over s2idle for suspend
      ];

      boot.kernelPackages = pkgs.linuxPackages_latest;

      system.stateVersion = "25.11";
    };
}
