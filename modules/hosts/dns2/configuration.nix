# See modules/hosts/dns1/configuration.nix -- identical config, second
# half of the redundant pair, upgrading on a different day.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.dns2 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.dns2 ];
  };

  flake.modules.nixos.dns2 = {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      lxc-host
      blocky
    ];

    custom.lxc-host.autoUpgrade.day = 5;

    networking.hostName = "dns2";

    system.stateVersion = "26.05";
  };
}
