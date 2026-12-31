# Baseline for a headless, root-only NixOS system running as a native
# Proxmox LXC (not a VM) -- the LXC counterpart to container-host.nix +
# proxmox-vm.nix; the shared server settings live in server-base.nix.
# Pulled in by lightweight, trusted-zone-only hosts that don't need a VM's
# hardware/hypervisor isolation (e.g. dns1/dns2, see
# modules/hosts/dns1/configuration.nix) and run their service as a plain
# NixOS systemd unit instead of a podman/OCI container.
#
# Provisioning note: Proxmox can't create a NixOS LXC through its own
# template UI/API the way it can a VM. Build the initial image with
#   nix build .#nixosConfigurations.<host>.config.system.build.tarball
# (no nixos-generators needed -- it's deprecated/upstreamed as of NixOS
# 25.05 anyway, and the virtualisation/proxmox-lxc.nix module imported
# below already defines this output directly). Import the resulting
# tarball as a Proxmox LXC template, then clone/start it. Day-to-day
# updates after that go through the normal
# `nixos-rebuild switch --flake .#<host>` over SSH, same as every other
# host here -- the tarball only matters for first boot.
{ self, ... }:
{
  flake.modules.nixos.lxc-host =
    { modulesPath, ... }:
    {
      imports = [
        self.modules.nixos.server-base
        "${modulesPath}/virtualisation/proxmox-lxc.nix"
      ];

      # Hostname comes from this host's own configuration.nix like every
      # other host in the repo, instead of /etc/hostname as populated by
      # Proxmox (the module's default when manageHostName = false).
      proxmoxLXC.manageHostName = true;

      # DHCP/network config comes from Proxmox (systemd-networkd picks it
      # up) rather than from Nix options -- simplest for a first pass;
      # revisit with proxmoxLXC.manageNetwork = true + a static
      # networking.interfaces.*.ipv4.addresses block if these need a
      # fixed IP outside of a DHCP reservation.

      # An LXC has no kernel of its own, so the new generation can go live
      # right away instead of waiting for a reboot.
      custom.auto-upgrade.operation = "switch";
    };
}
