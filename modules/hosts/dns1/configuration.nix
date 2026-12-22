# Proxmox LXC running native services.blocky (no VM, no podman) --
# confirmed working against real Unifi/Steam-prefill/internal DNS
# forwarding on real hardware, Dec 2026. Replaces the old dns1/dns2
# (Proxmox VM + podman container, see git history for
# modules/virtualization/blocky.nix's prior content) now that it's
# proven out -- Blocky here is trusted-zone-only DNS forwarding, so it
# doesn't need a VM's hardware isolation the way the original design
# assumed. dns1 and dns2 run the identical config as a redundant pair,
# upgrading on different days.
{ inputs, self, ... }:
{
  flake.nixosConfigurations.dns1 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.dns1 ];
  };

  flake.modules.nixos.dns1 = {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      lxc-host
      blocky
    ];

    custom.lxc-host.autoUpgrade.day = 4;

    networking.hostName = "dns1";

    system.stateVersion = "26.05";
  };
}
