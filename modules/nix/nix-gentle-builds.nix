# Gentle, reliable local builds for small VMs/LXCs that run real services.
# An unattended `nixos-upgrade` (or any local build) should take longer
# rather than starve the services or run out of memory and fail. Most of an
# upgrade comes from attic / cache.nixos.org anyway; this matters for the few
# things that have to build locally. mkDefault throughout, so one host can
# loosen it if it ever needs to.
{
  flake.modules.nixos.nix-gentle-builds =
    { lib, ... }:
    {
      nix.settings = {
        # One derivation at a time, one core each: at most a single compiler
        # in memory, and the other vCPUs stay free for the services.
        max-jobs = lib.mkDefault 1;
        cores = lib.mkDefault 1;
        # If a cache is unreachable or misses a path, build it locally instead
        # of failing the whole upgrade.
        fallback = lib.mkDefault true;
        # Ride out a flaky network instead of failing a download.
        connect-timeout = lib.mkDefault 15;
        download-attempts = lib.mkDefault 10;
      };

      # Builds run at the lowest priority. `batch` (not `idle`) so a busy host
      # still gives them CPU time and the upgrade finishes; I/O stays
      # best-effort at the lowest priority for the same reason.
      nix.daemonCPUSchedPolicy = lib.mkDefault "batch";
      nix.daemonIOSchedClass = lib.mkDefault "best-effort";
      nix.daemonIOSchedPriority = lib.mkDefault 7;
    };
}
