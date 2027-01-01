# Generic disko-partitioned Proxmox VM disk layout and hardware profile.
# Pulls in the disko NixOS module itself, so a host gets `disko.devices`
# (e.g. for a second data disk, see attic/nextcloud) just by importing this.
{ inputs, ... }:
{
  flake.modules.nixos.proxmox-vm =
    { lib, ... }:
    {
      imports = [ inputs.disko.nixosModules.disko ];

      # Declarative partition table for the Proxmox VM disk. Consumed both by
      # `disko` at install time (partitions + formats + mounts /dev/sda) and
      # by the built system (contributes the matching `fileSystems.*`
      # entries), so there is no hand-written fstab to keep in sync.
      disko.devices.disk.main = {
        device = "/dev/sda";
        type = "disk";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "512M";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                mountpoint = "/";
              };
            };
          };
        };
      };

      # Hand-written for a Proxmox VM (no real hardware to detect). Covers the
      # virtio devices Proxmox exposes; fileSystems come from disko above
      # instead of a `nixos-generate-config` scan.
      boot.initrd.availableKernelModules = [
        "ahci"
        "xhci_pci"
        "virtio_pci"
        "virtio_scsi"
        "sd_mod"
        "sr_mod"
      ];
      boot.initrd.kernelModules = [ ];
      boot.kernelModules = [ ];
      boot.extraModulePackages = [ ];

      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

      # Proxmox metrics/actions (shutdown, status, IP reporting) go through
      # the guest agent.
      services.qemuGuest.enable = true;

      # Grow root to fill the disk on every boot, not just once at install
      # time — covers a VM whose virtual disk got resized bigger in Proxmox
      # later. `growPartition` extends the GPT partition itself (no-op if
      # already full size); `autoResize` then grows the ext4 filesystem to
      # match via `x-systemd.growfs`. Both are needed.
      boot.growPartition = true;
      fileSystems."/".autoResize = true;

      # Weekly TRIM so blocks freed by nix GC / container prunes actually get
      # returned to Proxmox's (thin-provisioned) storage, not just freed
      # inside the VM's own filesystem.
      services.fstrim.enable = true;

      # The disko layout has no swap partition. Compressed RAM swap gives a
      # memory spike from evaluation or a build somewhere to go besides the
      # OOM killer. It costs nothing until it is used.
      zramSwap = {
        enable = lib.mkDefault true;
        memoryPercent = lib.mkDefault 50;
      };
    };
}
