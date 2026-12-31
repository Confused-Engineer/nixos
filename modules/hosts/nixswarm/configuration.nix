# Proxmox VM clones of server-template, running as Docker Swarm nodes —
# replacing the Ubuntu Swarm-1/2/3 VMs. The proxmox-vm and container-host
# aspects carry the shared disk/OS boilerplate; the swarm-node aspect
# carries Docker, the NFS client, and the keepalived VIP
# (modules/virtualization/swarm-node.nix). nixswarm-1/2/3 differ only in
# hostname, VIP priority and upgrade day, so all three are generated here.
{ lib, self, ... }:
let
  nodes = {
    # Highest live priority holds the VIP. Each node gets its own upgrade
    # day (see auto-upgrade.nix for the days already taken).
    nixswarm-1 = {
      priority = 150; # primary
      day = 1;
    };
    nixswarm-2 = {
      priority = 100;
      day = 2;
    };
    nixswarm-3 = {
      priority = 50;
      day = 3;
    };
  };
in
{
  hosts = lib.mapAttrs (_: _: { }) nodes;

  flake.modules.nixos = lib.mapAttrs (name: node: {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      proxmox-vm
      container-host
      swarm-node
    ];

    custom.swarm-node.vip.priority = node.priority;
    custom.auto-upgrade.day = node.day;

    networking.hostName = name;

    system.stateVersion = "26.05";
  }) nodes;
}
