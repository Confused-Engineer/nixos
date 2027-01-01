# Unattended `system.autoUpgrade` from this repo on GitHub, the one place the
# flake URL, flags and retry policy live. The defaults are the workstation
# schedule (weekly, `boot`, no reboot); server-base switches servers to a
# monthly rebuild + reboot, and a host in a redundant group picks its own
# day of the month with `custom.auto-upgrade.day`.
{
  flake.modules.nixos.auto-upgrade =
    { lib, config, ... }:
    let
      cfg = config.custom.auto-upgrade;
      ownDay = cfg.day != null;
    in
    {
      options.custom.auto-upgrade = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Unattended rebuild from github:Confused-Engineer/nixos. Off for
            hosts that must never rebuild on their own: `server-template`
            (converted to a Proxmox template right after install) and
            `surface` (no binary cache for its kernel).
          '';
        };

        dates = lib.mkOption {
          type = lib.types.str;
          default = "Sun 08:00";
          description = "systemd calendar spec for the upgrade. Ignored when `day` is set.";
        };

        randomizedDelaySec = lib.mkOption {
          type = lib.types.str;
          default = "30min";
          description = "Random delay added to `dates`. Ignored when `day` is set.";
        };

        operation = lib.mkOption {
          type = lib.types.enum [
            "boot"
            "switch"
          ];
          default = "boot";
          description = "`boot` activates the new generation on the next boot, `switch` right away.";
        };

        allowReboot = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Reboot when the new generation changes the kernel or initrd. Only for unattended hosts.";
        };

        day = lib.mkOption {
          type = lib.types.nullOr (lib.types.ints.between 1 28);
          default = null;
          description = ''
            Give this host its own upgrade day of the month (04:00) instead of
            the shared slot. Set a different day on each member of a redundant
            group (the nixswarm managers, dns1/dns2) so they never rebuild and
            reboot at the same time. Days in use: nixswarm 1-3, dns1/dns2 4-5,
            nextcloud 6, swarm-nfs 7.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        system.autoUpgrade = {
          enable = true;
          flake = "github:Confused-Engineer/nixos#${config.networking.hostName}";
          flags = [
            "--refresh"
            "--no-write-lock-file"
          ];
          inherit (cfg) operation allowReboot;

          # A host with its own day gets a run bounded well inside that 24h
          # slot, so neighbouring days can never overlap: no random delay, at
          # most 4h per attempt (below) and at most 3 attempts. No
          # `persistent` catch-up: after a cluster-wide outage every member
          # would catch up at boot at the same time. A missed day waits a month.
          dates = if ownDay then "*-*-${lib.fixedWidthNumber 2 cfg.day} 04:00:00" else cfg.dates;
          randomizedDelaySec = if ownDay then "0" else cfg.randomizedDelaySec;
          persistent = !ownDay;
        };

        # A failed upgrade (network blip, cache down, OOM) retries instead of
        # waiting for the next scheduled run: three attempts, 15 minutes apart.
        # With its own day the attempts are counted over the whole day rather
        # than 2h, since slow attempts would otherwise slip out of the window
        # and retry without limit. Worst case ends ~12h35m after 04:00.
        systemd.services.nixos-upgrade = {
          serviceConfig = {
            Restart = "on-failure";
            RestartSec = "15min";
          }
          // lib.optionalAttrs ownDay { TimeoutStartSec = "4h"; };
          unitConfig = {
            StartLimitIntervalSec = if ownDay then "24h" else "2h";
            StartLimitBurst = 3;
          };
        };
      };
    };
}
