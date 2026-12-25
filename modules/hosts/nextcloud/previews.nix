# Thumbnail pre-generation, replacing the old VM's root crontab:
#   0 0 * * *  ... occ preview:pre-generate
#   0 4 * * 0  ... occ files:scan --all --generate-metadata
# Generating previews ahead of time means browsing Photos/Files serves cached
# thumbnails instead of rendering them on the fly (CPU spikes) on first view.
# Needs the Preview Generator app enabled in Nextcloud (restored with the
# rest of the instance from the AIO backup).
#
# systemd timers instead of cron: a run still going when the next one is due
# is simply not started twice (the unit is already active), missed runs
# (VM off) are caught up at boot via Persistent=, output lands in the
# journal, and both units are skipped, not failed, while AIO has the
# nextcloud container stopped (nightly backup, container updates).
{
  flake.modules.nixos.nextcloud =
    { config, pkgs, ... }:
    let
      docker = "${config.virtualisation.docker.package}/bin/docker";
      container = "nextcloud-aio-nextcloud"; # created by the mastercontainer

      # ExecCondition: exit 1 = skip this run cleanly.
      containerRunning = pkgs.writeShellScript "nextcloud-container-running" ''
        [ "$(${docker} inspect -f '{{.State.Running}}' ${container} 2>/dev/null)" = true ] || exit 1
      '';

      # `nice` runs inside the container (busybox in AIO's Alpine image), so
      # this work yields to web requests. The systemd unit's own Nice= would
      # not apply: `docker exec` processes live in the container's cgroup,
      # not this unit's.
      occ = args: "${docker} exec -u www-data ${container} nice -n 19 php /var/www/html/occ ${args}";

      mkJob = description: args: {
        inherit description;
        after = [ "docker.service" ];
        requisite = [ "docker.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecCondition = containerRunning;
          ExecStart = occ args;
        };
      };
    in
    {
      systemd.services = {
        # Processes only the queue of files added/changed since the last run,
        # so frequent runs are cheap. Every 10 min (Preview Generator's own
        # recommendation) instead of nightly: new uploads get thumbnails
        # within minutes, before most of them are ever viewed, and the work is
        # spread out instead of landing in one midnight burst.
        nextcloud-preview-pregenerate = mkJob "Nextcloud: pre-generate queued previews" "preview:pre-generate";

        # Picks up files that land in the datadir outside Nextcloud and
        # (re)builds Photos metadata; new files found here are queued for the
        # pre-generate job above.
        nextcloud-files-scan = mkJob "Nextcloud: full file scan with metadata" "files:scan --all --generate-metadata";
      };

      # Nightly schedule on this host (local time, America/New_York):
      #   ~00:00        AIO backup (set in the AIO interface) — containers stopped
      #   00:00-01:59   no pre-generate runs: they'd be skipped, or killed
      #                 mid-run when the backup stops the container
      #   Sun 02:00     weekly file scan, after the backup and its restart
      #   04:00 on 6th  monthly auto-upgrade + reboot (configuration.nix)
      # A job that still finds the container stopped is skipped, not failed.
      systemd.timers = {
        nextcloud-preview-pregenerate = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 02..23:00/10:00"; # every 10 min, except 00:00-01:59
            Persistent = true;
          };
        };

        nextcloud-files-scan = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "Sun *-*-* 02:00:00";
            Persistent = true;
          };
        };
      };
    };
}
