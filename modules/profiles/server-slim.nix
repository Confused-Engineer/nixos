# Leaner closures for the headless, root-only servers (every server-base
# host: the Proxmox VMs and LXCs). Drops things these boxes never use and
# keeps everything they do, including `nixos-rebuild`, `nix`, nano, less
# and logrotate (it rotates btmp, which fills up with failed SSH logins).
#
# Measured on dns1 (LXC) and server-template (VM): about -290MB each,
# 1085 -> 792MB and 1329 -> 1052MB.
{
  flake.modules.nixos.server-slim =
    { config, ... }:
    {
      # The biggest win (~208MB): by default the whole nixpkgs source is
      # copied into the system closure so `nix shell nixpkgs#foo` and
      # `nix-shell -p foo` use the exact nixpkgs the host was built from.
      # Point the registry at that same revision on GitHub instead: same
      # pin, fetched only if someone actually runs one of those commands.
      nixpkgs.flake = {
        setFlakeRegistry = false;
        setNixPath = false;
      };
      nix.registry.nixpkgs.to = {
        type = "github";
        owner = "NixOS";
        repo = "nixpkgs";
        rev = config.system.nixos.revision;
      };
      nix.nixPath = [ "nixpkgs=flake:nixpkgs" ];
      # Flakes only; nothing here uses channels.
      nix.channel.enable = false;

      # Installer/inspection tools for setting up a machine from inside it
      # (nixos-generate-config alone pulls btrfs and bcachefs tools). These
      # hosts are installed from outside with disko. nixos-rebuild and
      # nixos-version stay.
      system.tools = {
        nixos-build-vms.enable = false;
        nixos-enter.enable = false;
        nixos-generate-config.enable = false;
        nixos-install.enable = false;
        nixos-option.enable = false;
      };

      # Root-only SSH (server-base), so there's nobody to sudo from.
      security.sudo.enable = false;

      # Desktop plumbing with nothing to serve on a headless host.
      fonts.fontconfig.enable = false;
      xdg = {
        autostart.enable = false;
        icons.enable = false;
        mime.enable = false;
        sounds.enable = false;
      };

      # Prints a hint when an unpatched foreign binary is run; those just
      # fail with "not found" instead.
      environment.stub-ld.enable = false;

      # The disks are plain GPT partitions (proxmox-vm, vm-data-disk), so
      # the LVM and bcache udev rules and tools have nothing to assemble.
      services.lvm.enable = false;
      boot.bcache.enable = false;
    };
}
