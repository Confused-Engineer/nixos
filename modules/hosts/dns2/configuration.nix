# Proxmox VM clone of server-template, running as a Blocky DNS resolver.
# The proxmox-vm and container-host aspects carry the shared disk/OS
# boilerplate; the blocky aspect carries the DNS container itself
# (modules/virtualization/blocky.nix). dns1 and dns2 run the identical
# config as a redundant pair, upgrading on different days.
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

      proxmox-vm
      container-host
      blocky
    ];

    # 4th/5th: after the nixswarm managers (1st-3rd, which also serve DNS on
    # the VIP), so no two DNS servers ever upgrade at once.
    custom.container-host.autoUpgrade.day = 5;

    networking.hostName = "dns2";

    system.stateVersion = "26.05";
  };
}
