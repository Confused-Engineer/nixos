# Baseline for a headless, root-only, container-only Proxmox VM: every
# server host imports this (together with proxmox-vm) instead of repeating
# the same ~60 lines. Host files keep only what's actually per-host:
# networking.hostName, extra aspects, and containers.nix.
{ self, config, ... }:
let
  inherit (config) sshKeys;
in
{
  flake.modules.nixos.container-host =
    { lib, config, ... }:
    let
      cfg = config.custom.container-host;
      ownDay = cfg.autoUpgrade.enable && cfg.autoUpgrade.day != null;
    in
    {
      imports = with self.modules.nixos; [
        boot
        gc
      ];

      options.custom.container-host = {
        engine = lib.mkOption {
          type = lib.types.enum [
            "podman"
            "docker"
          ];
          default = "podman";
          description = ''
            Container engine behind oci-containers. Podman everywhere except
            where something needs the real Docker daemon — e.g. Docker Swarm
            on the nixswarm-* hosts (see swarm-node.nix), which podman can't do.
          '';
        };

        autoUpgrade.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Unattended monthly rebuild+reboot via `system.autoUpgrade`. Leave
            this off for a host like `server-template` that gets shut down and
            converted to a Proxmox template right after install, rather than
            running long-term unattended.
          '';
        };

        autoUpgrade.day = lib.mkOption {
          type = lib.types.nullOr (lib.types.ints.between 1 28);
          default = null;
          description = ''
            Give this host its own upgrade day of the month (04:00) instead of
            the shared slot (the 1st, 04:00 + up to 5h random). Set a different
            day on each member of a redundant group (the nixswarm managers,
            dns1/dns2) so they never rebuild and reboot at the same time.
          '';
        };
      };

      config = {
        # UEFI + systemd-boot — give the VM an OVMF/EFI disk in Proxmox.
        custom.boot.systemd = true;

        # Keep only the current generation + 1 previous — these boxes are
        # backed up, so anything further back is "restore from backup"
        # territory anyway.
        custom.gc.generations = 2;

        nix.settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          trusted-users = [ "root" ];
          # Hardlink identical files across store paths — real disk savings on
          # a small VM disk, at the cost of a little extra CPU during GC.
          auto-optimise-store = true;
          # Belt-and-suspenders: trigger GC automatically the moment free space
          # drops below 1GB, not just on the weekly timer. Stops once 3GB is
          # free.
          min-free = 1 * 1024 * 1024 * 1024;
          max-free = 3 * 1024 * 1024 * 1024;
        };

        # oci-containers defaults to the podman backend (stateVersion >= 22.05),
        # which speaks the Docker API over its own socket rather than
        # /var/run/docker.sock. dockerSocket.enable symlinks the podman socket
        # to that path so Docker-oriented images (portainer, docker-socket-
        # proxy) keep working unmodified.
        virtualisation.podman.dockerSocket.enable = cfg.engine == "podman";

        # Weekly `podman system prune`, so image/layer churn from updating
        # containers doesn't accumulate forever.
        virtualisation.podman.autoPrune.enable = cfg.engine == "podman";

        # Docker variant of the above: the real daemon owns
        # /var/run/docker.sock, weekly `docker system prune` for the same churn.
        virtualisation.docker = lib.mkIf (cfg.engine == "docker") {
          enable = true;
          autoPrune.enable = true;
        };
        virtualisation.oci-containers.backend = cfg.engine;

        # systemd-nspawn/machinectl containers — a separate subsystem from the
        # podman containers these hosts actually run; nothing here uses it.
        boot.enableContainers = false;

        # Weekly TRIM so blocks freed by nix GC / podman prune actually get
        # returned to Proxmox's (thin-provisioned) storage, not just freed
        # inside the VM's own filesystem.
        services.fstrim.enable = true;

        # Unattended VM, nobody's rotating logs by hand — bound the journal.
        # SystemMaxUse caps persistent storage, RuntimeMaxUse caps the
        # in-memory journal used whenever persistent storage isn't set up.
        services.journald.settings.Journal = {
          SystemMaxUse = "200M";
          RuntimeMaxUse = "100M";
        };

        # cloud-init renders networkd config from Proxmox-supplied metadata per
        # clone, so networkd (not the scripted dhcpcd backend) has to own it.
        networking.useNetworkd = true;

        time.timeZone = "America/New_York";
        i18n.defaultLocale = "en_US.UTF-8";

        # Headless container host — skip building/installing man pages, the
        # NixOS manual, and option docs; nothing here ever reads them.
        documentation.enable = false;
        documentation.nixos.enable = false;
        documentation.man.enable = false;
        documentation.doc.enable = false;
        documentation.info.enable = false;

        # perl/rsync/strace ship on every NixOS system by default even though
        # nothing here uses them — switch-to-configuration-ng (Rust) doesn't
        # need perl like the old activation script did, so there's no hidden
        # dependency on it either. Explicitly documented as safe to drop for a
        # minimal host.
        environment.defaultPackages = [ ];

        # Proxmox metrics/actions (shutdown, status, IP reporting) go through
        # the guest agent; cloud-init applies the per-clone metadata Proxmox
        # injects.
        services.qemuGuest.enable = true;
        services.cloud-init = {
          enable = true;
          network.enable = true;
        };

        # Grow root to fill the disk on every boot, not just once at template
        # install time — covers a clone whose virtual disk got resized bigger
        # in Proxmox after the VM already existed. `growPartition` extends the
        # GPT partition itself (systemd service, runs unconditionally, no-op if
        # already full size); `autoResize` then grows the ext4 filesystem to
        # match via `x-systemd.growfs`. Both are needed — growing the partition
        # alone leaves the filesystem the old size.
        boot.growPartition = true;
        fileSystems."/".autoResize = true;

        # Root-only SSH: rootful podman means a container escape already lands
        # at host root, so a separate wheel/sudo user buys no real privilege
        # separation here — it only matters for a lateral pivot from another
        # account, which isn't this host's threat model.
        services.openssh = {
          enable = true;
          settings.PasswordAuthentication = false;
          settings.AllowUsers = [ "root" ];
          settings.PermitRootLogin = "prohibit-password";
        };
        users.users.root.openssh.authorizedKeys.keys = sshKeys.david;

        # Forcibly reconcile /etc/passwd et al. to exactly what's declared here
        # on every switch, instead of leaving removed accounts (and their old
        # password hashes) lingering on disk indefinitely. No manual user
        # management happens on these boxes anyway.
        users.mutableUsers = false;

        # Monthly, unattended, restart if the new generation needs it — nobody's
        # watching a headless VM's console.
        system.autoUpgrade = lib.mkMerge [
          (lib.mkIf cfg.autoUpgrade.enable {
            enable = true;
            flake = "github:Confused-Engineer/nixos#${config.networking.hostName}";
            flags = [
              "--refresh"
              "--no-write-lock-file"
            ];
            dates = lib.mkDefault "*-*-01 04:00:00";
            operation = "boot";
            randomizedDelaySec = lib.mkDefault "5h";
            allowReboot = true;
          })

          # A host with its own day gets a run bounded well inside that 24h slot,
          # so neighbouring days can never overlap: no random delay, at most 4h
          # per attempt, and at most 3 attempts (proxmox-vm.nix: StartLimitBurst
          # = 3, 15min apart) counted over the whole day rather than 2h, since
          # slow attempts would otherwise slip out of the 2h window and retry
          # without limit. Worst case ends ~12h35m after 04:00 (incl. reboot).
          # No `persistent` catch-up: after a cluster-wide outage every member
          # would catch up at boot at the same time. A missed day waits a month.
          (lib.mkIf ownDay {
            dates = "*-*-${lib.fixedWidthNumber 2 cfg.autoUpgrade.day} 04:00:00";
            randomizedDelaySec = "0";
            persistent = false;
          })
        ];
        systemd.services.nixos-upgrade = lib.mkIf ownDay {
          serviceConfig.TimeoutStartSec = "4h";
          unitConfig.StartLimitIntervalSec = lib.mkForce "24h";
        };
      };
    };
}
