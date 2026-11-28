# Proxmox VM clone of server-template, running as a Docker Swarm node —
# replaces the Ubuntu Swarm-1/2/3 VMs. The proxmox-vm and container-host
# aspects carry the shared disk/OS boilerplate; the swarm-node aspect
# carries Docker, the /mnt/configs NFS share, and the keepalived VIP
# (modules/virtualization/swarm-node.nix). nixswarm-1/2/3 differ only in
# hostname, VIP priority and upgrade day.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.nixswarm-1 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.nixswarm-1 ];
  };

  flake.modules.nixos.nixswarm-1 = {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      proxmox-vm
      container-host
      swarm-node
    ];

    custom.swarm-node.vip.priority = 150; # 1 = 150 (primary), 2 = 100, 3 = 50
    custom.container-host.autoUpgrade.day = 1; # 1st/2nd/3rd; dns1/dns2 take the 4th/5th

    networking.hostName = "nixswarm-1";

    system.stateVersion = "26.05";
  };
}
