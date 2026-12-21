# See modules/hosts/lxc-blocky-1/configuration.nix -- identical config,
# second half of the redundant pair, upgrading on a different day.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.lxc-blocky-2 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.lxc-blocky-2 ];
  };

  flake.modules.nixos.lxc-blocky-2 = {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      lxc-host
      blocky-native
    ];

    custom.lxc-host.autoUpgrade.day = 5;

    networking.hostName = "lxc-blocky-2";

    system.stateVersion = "26.05";
  };
}
