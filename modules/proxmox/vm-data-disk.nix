# A dedicated second disk for a VM server's data, kept off the OS disk.
# Requires proxmox-vm (which brings the disko module). One option, the
# mountpoint; everything else is the same on every host that uses it:
#
#   - disko partitions, formats (ext4) and mounts /dev/sdb, and contributes
#     the matching `fileSystems` entry, so there's no UUID to go stale.
#     In Proxmox, add it as a second disk on the same VirtIO SCSI single
#     controller as the OS disk so it lands on /dev/sdb. disko wipes BOTH
#     sda and sdb at install.
#   - It grows to fill its virtual disk on every boot, so enlarging it in
#     Proxmox is all it takes: `growpart-data` extends the partition (a copy
#     of boot.growPartition, which only handles `/`), then `autoResize`
#     (x-systemd.growfs) grows ext4 right after mounting.
#   - `nofail` keeps a missing disk from blocking boot. The services named in
#     `requiredBy` get `RequiresMountsFor`, so they stay down instead of
#     silently writing to the root disk when the mount is missing.
{
  flake.modules.nixos.vm-data-disk =
    {
      lib,
      config,
      pkgs,
      utils,
      ...
    }:
    let
      cfg = config.custom.vm-data-disk;
      mountUnit = "${utils.escapeSystemdPath cfg.mountpoint}.mount";
    in
    {
      options.custom.vm-data-disk = {
        mountpoint = lib.mkOption {
          type = lib.types.str;
          example = "/mnt/data";
          description = "Where the data disk is mounted.";
        };

        requiredBy = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "docker" ];
          description = "systemd services (without .service) that must not start without the data disk mounted.";
        };
      };

      config = {
        disko.devices.disk.data = {
          device = "/dev/sdb";
          type = "disk";
          content = {
            type = "gpt";
            partitions.data = {
              size = "100%";
              content = {
                type = "filesystem";
                format = "ext4";
                inherit (cfg) mountpoint;
                mountOptions = [
                  "noatime"
                  "nofail"
                ];
              };
            };
          };
        };

        fileSystems.${cfg.mountpoint}.autoResize = true;

        systemd.services = {
          growpart-data = {
            wantedBy = [ mountUnit ];
            before = [
              mountUnit
              "shutdown.target"
            ];
            after = [ "dev-sdb.device" ];
            conflicts = [ "shutdown.target" ];
            unitConfig = {
              DefaultDependencies = false;
              # Disk missing: skip quietly and let `nofail` handle the mount.
              ConditionPathExists = "/dev/sdb";
            };
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              TimeoutSec = "infinity";
              # growpart returns 1 if the partition is already grown
              SuccessExitStatus = "0 1";
              ExecStart = "${pkgs.cloud-utils.guest}/bin/growpart /dev/sdb 1";
            };
          };
        }
        // lib.genAttrs cfg.requiredBy (_: {
          unitConfig.RequiresMountsFor = [ cfg.mountpoint ];
        });
      };
    };
}
