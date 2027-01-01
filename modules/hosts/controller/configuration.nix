# Proxmox VM clone of server-template, running as a container host.
# The proxmox-vm and server-vm aspects carry all the shared disk/OS
# boilerplate (modules/profiles/, modules/proxmox/). This host adds only its
# containers (containers.nix, which also contributes to this host module).
{ self, ... }:
{
  hosts.controller = { };

  flake.modules.nixos.controller = {
    imports = with self.modules.nixos; [
      nixpkgs
      attic-cache

      proxmox-vm
      server-vm
    ];

    networking.hostName = "controller";

    system.stateVersion = "26.05";
  };
}
