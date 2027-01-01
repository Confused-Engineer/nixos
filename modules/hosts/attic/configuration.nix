# Proxmox VM, cloned from server-template, running atticd — this repo's own
# binary cache. The proxmox-vm and server-vm aspects
# (modules/profiles/, modules/proxmox/) carry the shared disk/OS boilerplate the same
# way controller and dns1 use them, even though this host runs no podman
# containers — the baseline (root-only SSH, disko root disk, auto-upgrade,
# growPartition, journald limits, etc.) still applies. This file only has
# what's actually specific to this host: the second data disk and atticd
# itself.
#
# TLS termination and the public https://attic.a5f.org hostname are handled
# by Traefik outside this repo — this host only ever speaks plain HTTP on
# :8080 on the LAN.
#
# Unlike every other host it does not import `attic-cache`: it IS the cache.
{ self, ... }:
{
  hosts.attic = { };

  flake.modules.nixos.attic =
    { pkgs, ... }:
    {
      imports = with self.modules.nixos; [
        nixpkgs
        proxmox-vm
        server-vm
        vm-data-disk
      ];

      networking.hostName = "attic";
      networking.firewall.allowedTCPPorts = [ 8080 ];

      # atticd's NAR/chunk store lives on its own disk (vm-data-disk.nix);
      # atticd won't start without it mounted. Postgres stays on the root disk.
      custom.vm-data-disk = {
        mountpoint = "/mnt/attic";
        requiredBy = [ "atticd" ];
      };

      services.atticd = {
        enable = true;

        environmentFile = "/etc/atticd.env";

        settings = {
          listen = "[::]:8080";
          # Name the role explicitly. Without `user=`, sqlx falls back to the
          # process's own user name, which atticd can't resolve inside its
          # DynamicUser + PrivateUsers sandbox; it then connects as
          # "anonymous" and peer auth rejects it, crash-looping atticd.
          database.url = "postgresql:///atticd?host=/run/postgresql&user=atticd";

          jwt = { };

          # The data disk (custom.vm-data-disk above).
          storage = {
            type = "local";
            path = "/mnt/attic";
          };

          # Data chunking
          #
          # Warning: If you change any of the values here, it will be
          # difficult to reuse existing chunks for newly-uploaded NARs
          # since the cutpoints will be different. As a result, the
          # deduplication ratio will suffer for a while after the change.
          chunking = {
            # The minimum NAR size to trigger chunking. Must stay non-zero —
            # at 0, atticd stores each NAR as one monolithic object with no
            # dedup, so a large upload becomes one long-running request instead
            # of many small chunked ones.
            nar-size-threshold = 64 * 1024; # 64 KiB

            min-size = 16 * 1024; # 16 KiB
            avg-size = 64 * 1024; # 64 KiB
            max-size = 256 * 1024; # 256 KiB
          };

          # zstd level 8 is well past the point of diminishing returns for NARs
          # and costs real CPU on a 1-vCPU guest, holding each upload connection
          # open longer. 3 compresses nix store paths nearly as well, much faster.
          compression = {
            type = "zstd";
            level = 3;
          };

          # GC sweeps unreferenced chunks. Per-cache retention is set with
          # `attic cache configure <name> --retention-period <duration>`;
          # this is just the global default for caches that don't override.
          garbage-collection = {
            interval = "12 hours";
            default-retention-period = "2 weeks";
          };
        };
      };

      services.postgresql = {
        enable = true;
        ensureDatabases = [ "atticd" ];
        ensureUsers = [
          {
            name = "atticd";
            ensureDBOwnership = true;
          }
        ];
      };

      systemd.services.atticd = {
        after = [ "postgresql.service" ];
        requires = [ "postgresql.service" ];

        # atticd runs under a systemd DynamicUser, so /mnt/attic (owned by root
        # from the mount) isn't writable by it out of the box. The `+` prefix
        # runs this as root outside the sandbox before the daemon starts; the
        # transient `atticd` user resolves via nss-systemd, so `install` can hand
        # the storage directory to it. Idempotent — re-applied on every start.
        serviceConfig.ExecStartPre = [
          "+${pkgs.coreutils}/bin/install -d -o atticd -g atticd -m 0750 /mnt/attic"
        ];
      };

      environment.systemPackages = [
        pkgs.attic-client # `attic` CLI for managing the local server
      ];

      system.stateVersion = "26.05";
    };
}
