# Proxmox LXC running native services.blocky (no VM, no podman) --
# confirmed working against real Unifi/Steam-prefill/internal DNS
# forwarding on real hardware, Dec 2026. Replaces the old dns1/dns2
# (Proxmox VM + podman container, see git history for
# modules/virtualization/blocky.nix's prior content) now that it's
# proven out -- Blocky here is trusted-zone-only DNS forwarding, so it
# doesn't need a VM's hardware isolation the way the original design
# assumed. dns1 and dns2 run the identical config as a redundant pair,
# upgrading on different days; both are generated from this one file.
{ lib, self, ... }:
let
  # name = own upgrade day of the month (see auto-upgrade.nix for the days
  # already taken).
  nodes = {
    dns1 = 4;
    dns2 = 5;
  };
in
{
  hosts = lib.mapAttrs (_: _: { }) nodes;

  flake.modules.nixos = lib.mapAttrs (name: day: {
    imports = with self.modules.nixos; [
      nixpkgs
      binary-cache

      lxc-host
      blocky
    ];

    custom.auto-upgrade.day = day;

    networking.hostName = name;

    system.stateVersion = "26.05";
  }) nodes;
}
