# Baseline every headless, root-only server shares, whether it runs as a
# Proxmox VM (server-vm) or an LXC (server-lxc): nix settings, monthly
# unattended upgrades, bounded journal and store, no docs, root-only SSH.
# The VM/LXC aspects add only what's specific to how they run.
{ self, config, ... }:
let
  inherit (config) sshKeys;
in
{
  flake.modules.nixos.server-base =
    { ... }:
    {
      imports = with self.modules.nixos; [
        auto-upgrade
        nix-gc
        locale
        nix-gentle-builds
        server-slim
      ];

      # Monthly, unattended, reboot if the new generation needs it: nobody's
      # watching a headless server's console. Shared slot is the 1st, 04:00
      # plus up to 5h random; hosts in a redundant group set
      # `custom.auto-upgrade.day` instead.
      custom.auto-upgrade = {
        dates = "*-*-01 04:00:00";
        randomizedDelaySec = "5h";
        allowReboot = true;
      };

      # Keep only the current generation + 1 previous: these boxes are backed
      # up, so anything further back is "restore from backup" territory.
      custom.nix-gc.generations = 2;

      nix.settings = {
        trusted-users = [ "root" ];
        # Hardlink identical files across store paths: real disk savings on a
        # small disk, at the cost of a little extra CPU during GC.
        auto-optimise-store = true;
        # Belt-and-suspenders: trigger GC automatically the moment free space
        # drops below 1GB, not just on the weekly timer. Stops once 3GB is free.
        min-free = 1 * 1024 * 1024 * 1024;
        max-free = 3 * 1024 * 1024 * 1024;
      };

      # Unattended host, nobody's rotating logs by hand: bound the journal.
      # SystemMaxUse caps persistent storage, RuntimeMaxUse caps the in-memory
      # journal used whenever persistent storage isn't set up.
      services.journald.settings.Journal = {
        SystemMaxUse = "200M";
        RuntimeMaxUse = "100M";
      };

      # Headless: skip building/installing man pages, the NixOS manual and
      # option docs; nothing here ever reads them.
      documentation.enable = false;
      documentation.nixos.enable = false;
      documentation.man.enable = false;
      documentation.doc.enable = false;
      documentation.info.enable = false;

      # perl/rsync/strace ship on every NixOS system by default even though
      # nothing here uses them. switch-to-configuration-ng (Rust) doesn't need
      # perl, so there's no hidden dependency on it either.
      environment.defaultPackages = [ ];

      # Root-only SSH: these hosts run their services as root (rootful
      # containers, or one trusted-zone service), so a separate wheel/sudo
      # user buys no real privilege separation. It would only matter for a
      # lateral pivot from another account, which isn't the threat model here.
      services.openssh = {
        enable = true;
        settings.PasswordAuthentication = false;
        settings.AllowUsers = [ "root" ];
        settings.PermitRootLogin = "prohibit-password";
      };
      users.users.root.openssh.authorizedKeys.keys = sshKeys.david;

      # Reconcile /etc/passwd et al. to exactly what's declared on every
      # switch, instead of leaving removed accounts (and their old password
      # hashes) on disk. No manual user management happens on these boxes.
      users.mutableUsers = false;
    };
}
