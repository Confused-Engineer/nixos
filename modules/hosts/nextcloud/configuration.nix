# Proxmox VM, cloned from server-template, running Nextcloud All-in-One
# (AIO). Replaces the old Docker Compose VM: same mastercontainer settings,
# same /mnt/ncdata datadir, same NFS backup target. AIO is not packaged as a
# NixOS service on purpose here: the mastercontainer creates and updates
# its own sibling containers (apache, nextcloud, database, redis, talk,
# borgbackup, ...) through the Docker socket, so NixOS only provides the
# daemon, the disks and the mastercontainer itself (containers.nix).
#
# TLS and the public hostname are handled by Traefik on another host, the
# same as attic:
#   https://nc.a5f.org -> :11000  (AIO's apache container, APACHE_PORT)
#   https://<this VM>:8080        (AIO admin interface, self-signed; LAN only)
#
# Install and migration steps (disko wipes sda AND sdb; restoring the old
# instance from its borg backup on the NFS share) are in README.md
# "nextcloud".
{ inputs, self, ... }:
{
  flake.nixosConfigurations.nextcloud = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ self.modules.nixos.nextcloud ];
  };

  flake.modules.nixos.nextcloud =
    { ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        binary-cache

        proxmox-vm
        container-host
        data-disk
        docker-socket-proxy
      ];

      # AIO only supports the real Docker daemon: the mastercontainer drives
      # it through /var/run/docker.sock and its update path (watchtower)
      # expects Docker semantics. Podman's Docker-compatible socket isn't a
      # supported AIO target.
      custom.container-host.engine = "docker";

      # Own upgrade day (04:00 sharp, no random delay) instead of the shared
      # 1st-of-month 04:00-09:00 window: the build + reboot lands well clear of
      # the ~midnight AIO backup and the Sunday 02:00 file scan, and finishes
      # before the day starts. 1-3 are nixswarm, 4-5 dns1/dns2.
      custom.auto-upgrade.day = 6;

      networking.hostName = "nextcloud";

      # Docker DNATs published ports in its own iptables chains ahead of
      # nixos-fw, so these are reachable either way. Listed so the host's
      # exposed surface is readable in one place and stays open if that
      # ever changes.
      networking.firewall = {
        allowedTCPPorts = [
          8080 # AIO admin interface (mastercontainer)
          11000 # AIO apache (APACHE_PORT) — Traefik -> here
          3478 # Nextcloud Talk TURN (talk container)
          2375 # dockerproxy, read-only Docker API for homepage
        ];
        allowedUDPPorts = [
          3478 # Nextcloud Talk TURN
        ];
      };

      # Nextcloud's datadir on its own disk (data-disk.nix). It replaces the
      # old fstab line
      #   /dev/disk/by-uuid/9454f00e-... /mnt/ncdata ext4 defaults,exec,users
      # NEXTCLOUD_DATADIR in containers.nix points at this path and must never
      # change after AIO's first install. Every AIO container (and the datadir
      # bind mount) lives under Docker, so no Docker without the data disk:
      # AIO stays down instead of creating a fresh datadir on the root disk.
      custom.data-disk = {
        mountpoint = "/mnt/ncdata";
        requiredBy = [ "docker" ];
      };

      # -----------------------------------------------------------------------
      # AIO's borg backup target on TrueNAS. Same options as the old fstab
      # line; set "/mnt/backup" as the backup location in the AIO interface.
      # `hard` so a NAS blip stalls borg and resumes instead of corrupting the
      # repo with EIO mid-write. `nofail` so a NAS outage doesn't drop boot
      # into emergency mode; Nextcloud itself doesn't need the share to run,
      # so docker deliberately isn't made to wait on it.
      # -----------------------------------------------------------------------
      fileSystems."/mnt/backup" = {
        device = "10.87.6.21:/mnt/Data/NC-Backup";
        fsType = "nfs";
        options = [
          "rw"
          "nconnect=16"
          "tcp"
          "hard"
          "intr"
          "timeo=600"
          "retrans=2"
          "rsize=524288"
          "wsize=524288"
          "nofail"
        ];
      };

      system.stateVersion = "26.05";
    };
}
