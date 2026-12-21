# Proxmox LXC running native services.blocky -- a parallel, test-first
# alternative to the dns1/dns2 VM+podman pair (see modules/virtualization/
# lxc-host.nix and blocky-native.nix for why this is a separate aspect
# stack rather than converting dns1/dns2 in place). Blocky here is
# trusted-zone-only DNS forwarding (Unifi/DMZ/Steam prefill), so it
# doesn't need a VM's isolation the way dns1/dns2's original design
# assumed -- see the Dec 2026 chat history for the full reasoning.
#
# Intentionally a standalone host, not yet wired into dns1/dns2's rotation
# or any client's actual DNS config. Build + provision this (and
# lxc-blocky-2) per lxc-host.nix's provisioning note, test independently,
# and only then consider cutting clients over and deprovisioning dns1/dns2.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.lxc-blocky-1 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.lxc-blocky-1 ];
  };

  flake.modules.nixos.lxc-blocky-1 = {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      lxc-host
      blocky-native
    ];

    custom.lxc-host.autoUpgrade.day = 4;

    networking.hostName = "lxc-blocky-1";

    system.stateVersion = "26.05";
  };
}
