# Baseline for a headless, root-only NixOS system running as a native
# Proxmox LXC (not a VM) -- the LXC counterpart to container-host.nix +
# proxmox-vm.nix. Pulled in by lightweight, trusted-zone-only hosts that
# don't need a VM's hardware/hypervisor isolation (e.g. lxc-blocky-1/2,
# see modules/hosts/lxc-blocky-1/configuration.nix) and run their service
# as a plain NixOS systemd unit instead of a podman/OCI container.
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
{ self, config, ... }:
let
  inherit (config) sshKeys;
in
{
  flake.modules.nixos.lxc-host =
    { lib, config, modulesPath, ... }:
    let
      cfg = config.custom.lxc-host;
      ownDay = cfg.autoUpgrade.enable && cfg.autoUpgrade.day != null;
    in
    {
      imports = (with self.modules.nixos; [ gc ]) ++ [
        "${modulesPath}/virtualisation/proxmox-lxc.nix"
      ];

      options.custom.lxc-host = {
        autoUpgrade.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Unattended monthly rebuild via `system.autoUpgrade`. LXCs restart
            fast (no firmware/BIOS POST), so `allowReboot` is safe here too.
          '';
        };

        autoUpgrade.day = lib.mkOption {
          type = lib.types.nullOr (lib.types.ints.between 1 28);
          default = null;
          description = ''
            Give this host its own upgrade day of the month (04:00) instead
            of the shared slot, so a redundant pair (e.g. lxc-blocky-1/2)
            never rebuilds and reboots at the same time.
          '';
        };
      };

      config = {
        # Hostname comes from this host's own configuration.nix like every
        # other host in the repo, instead of /etc/hostname as populated by
        # Proxmox (the module's default when manageHostName = false).
        proxmoxLXC.manageHostName = true;

        # DHCP/network config comes from Proxmox (systemd-networkd picks it
        # up) rather than from Nix options -- simplest for a first pass;
        # revisit with proxmoxLXC.manageNetwork = true + a static
        # networking.interfaces.*.ipv4.addresses block if these need a
        # fixed IP outside of a DHCP reservation.

        nix.settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          trusted-users = [ "root" ];
          auto-optimise-store = true;
          # Belt-and-suspenders: trigger GC automatically the moment free
          # space drops below 1GB, not just on the weekly timer.
          min-free = 1 * 1024 * 1024 * 1024;
          max-free = 3 * 1024 * 1024 * 1024;

          # Gentle self-updates, same reasoning as proxmox-vm.nix: these are
          # small, single-purpose hosts, so an unattended upgrade build
          # shouldn't starve the one service actually running.
          max-jobs = lib.mkDefault 1;
          cores = lib.mkDefault 1;
          fallback = lib.mkDefault true;
          connect-timeout = lib.mkDefault 15;
          download-attempts = lib.mkDefault 10;
        };
        nix.daemonCPUSchedPolicy = lib.mkDefault "batch";
        nix.daemonIOSchedClass = lib.mkDefault "best-effort";
        nix.daemonIOSchedPriority = lib.mkDefault 7;

        # Weekly `nix-collect-garbage`, keep only the current generation + 1
        # previous -- same retention as container-host.nix.
        custom.gc.generations = 2;

        time.timeZone = "America/New_York";
        i18n.defaultLocale = "en_US.UTF-8";

        # Headless, single-purpose host -- skip docs nothing here reads.
        documentation.enable = false;
        documentation.nixos.enable = false;
        documentation.man.enable = false;
        documentation.doc.enable = false;
        documentation.info.enable = false;
        environment.defaultPackages = [ ];

        # Unattended journal bound -- nobody's rotating logs by hand here.
        services.journald.settings.Journal = {
          SystemMaxUse = "200M";
          RuntimeMaxUse = "100M";
        };

        # Root-only SSH, same reasoning as container-host.nix: these hosts
        # run one trusted-zone-only service as root (DynamicUser inside
        # that), so a separate wheel/sudo user buys no real privilege
        # separation that matters for this threat model.
        services.openssh = {
          enable = true;
          settings.PasswordAuthentication = false;
          settings.AllowUsers = [ "root" ];
          settings.PermitRootLogin = "prohibit-password";
        };
        users.users.root.openssh.authorizedKeys.keys = sshKeys.david;
        users.mutableUsers = false;

        # A failed upgrade (network blip, cache down) retries instead of
        # waiting a month for the next scheduled run.
        systemd.services.nixos-upgrade = lib.mkIf config.system.autoUpgrade.enable {
          serviceConfig = {
            Restart = "on-failure";
            RestartSec = "15min";
          };
          unitConfig = {
            StartLimitIntervalSec = "2h";
            StartLimitBurst = 3;
          };
        };

        system.autoUpgrade = lib.mkMerge [
          (lib.mkIf cfg.autoUpgrade.enable {
            enable = true;
            flake = "github:Confused-Engineer/nixos#${config.networking.hostName}";
            flags = [
              "--refresh"
              "--no-write-lock-file"
            ];
            dates = lib.mkDefault "*-*-01 04:00:00";
            operation = "switch";
            randomizedDelaySec = lib.mkDefault "5h";
            allowReboot = true;
          })

          (lib.mkIf ownDay {
            dates = "*-*-${lib.fixedWidthNumber 2 cfg.autoUpgrade.day} 04:00:00";
            randomizedDelaySec = "0";
            persistent = false;
          })
        ];
      };
    };
}
