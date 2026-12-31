# Proxmox VM clone of server-template: the swarm's NFS server, replacing the
# Ubuntu 24.04 swarm-nfs VM 1:1. It serves one share, /mnt/configs, which
# every stack on nixswarm-1/2/3 mounts as a Docker NFS volume (doco-cd). The
# export line, nfs.conf settings and thread count are copied from the old VM
# so clients see no difference. The Ubuntu VM's wazuh-agent was dropped
# (not in nixpkgs).
#
# Address: DHCP like the other servers, with the 10.87.6.20 reservation set
# in UniFi. The swarm stacks address the share by IP, so the reservation has
# to move to this VM (or this VM takes the old VM's MAC) at cutover. Disk
# migration and cutover steps are in README.md "swarm-nfs".
{ inputs, self, ... }:
{
  flake.nixosConfigurations.swarm-nfs = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.swarm-nfs ];
  };

  flake.modules.nixos.swarm-nfs =
    { ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        binary-cache

        proxmox-vm
        container-host # shared server baseline; no containers run here
        data-disk
      ];

      networking.hostName = "swarm-nfs";

      # Own upgrade day, after nixswarm (1-3), dns1/dns2 (4-5) and nextcloud
      # (6). A reboot here stalls storage for the whole swarm for a minute or
      # two (clients use `hard` mounts and resume), so it must never share a
      # day with a swarm node.
      custom.auto-upgrade.day = 7;

      # -----------------------------------------------------------------------
      # The export, identical to the old VM's /etc/exports. no_root_squash:
      # containers on the swarm nodes run as root and chown their own config
      # dirs. Ownership stays numeric (9987, 999, 568, ...) since NFSv4 with
      # sec=sys passes raw UIDs through, so none of those users exist here.
      # -----------------------------------------------------------------------
      services.nfs.server = {
        enable = true;
        exports = ''
          /mnt/configs 10.87.6.0/24(rw,sync,no_subtree_check,no_root_squash)
        '';
        nproc = 8; # the old VM's thread count (also the NixOS default)
        # Fixed ports for the NFSv3 side daemons so the firewall can allow
        # them. Every client is on NFSv4 today (the old server saw no v3
        # calls), but v3 stays enabled as it was on the old VM.
        statdPort = 4000;
        lockdPort = 4001;
        mountdPort = 4002;
      };

      # From the old VM's /etc/nfs.conf: mountd looks up group membership on
      # the server instead of trusting the client's list (lifts the 16-group
      # AUTH_SYS limit).
      services.nfs.settings.mountd.manage-gids = "y";

      # The Ubuntu server offered NFSv4.0 (+3 +4 +4.1 +4.2); this nfs-utils
      # turns 4.0 off by default. Re-enabled so a client pinned to vers=4.0
      # still mounts. Clients that don't pin a version negotiate 4.2 anyway.
      services.nfs.settings.nfsd."vers4.0" = "y";

      # nfsdcld (NFSv4 client tracking) talks to nfsd over a pipe that closes
      # when nfs-server stops; upstream's unit doesn't follow nfs-server, so
      # it then spins at 100% CPU logging "pipe read failed: Broken pipe"
      # until restarted. Tie its stop/restart to nfs-server's.
      systemd.services.nfsdcld.partOf = [ "nfs-server.service" ];

      # The old VM had no firewall at all; this opens exactly what NFS v3 + v4
      # use. v4 alone only needs 2049.
      networking.firewall =
        let
          ports = [
            111 # rpcbind (v3)
            2049 # nfsd
            4000 # statd (v3)
            4001 # lockd (v3)
            4002 # mountd (v3)
          ];
        in
        {
          allowedTCPPorts = ports;
          allowedUDPPorts = ports;
        };

      # The share's own disk (data-disk.nix), smaller than the old 64GB disk
      # (which held ~6GB); it grows in place when enlarged in Proxmox. Keep
      # the OLD data disk detached until install is done: disko formats sda
      # and sdb. nfs-server requires the mount, so a missing disk takes the
      # share down instead of exporting an empty directory on the root disk
      # that the swarm would then fill with fresh configs.
      custom.data-disk = {
        mountpoint = "/mnt/configs";
        requiredBy = [ "nfs-server" ];
      };

      system.stateVersion = "26.05";
    };
}
