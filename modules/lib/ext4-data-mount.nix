# `self.lib.mkExt4DataMount uuid`
#
# A `fileSystems.<path>` value for an extra ext4 data disk on a
# workstation, by UUID. `nofail` so a missing/unplugged disk never blocks
# boot; `users` + `exec` so david can mount it and run games/tools from it.
#
# Usage, inside a NixOS module:
#   fileSystems."/media/Games" = self.lib.mkExt4DataMount "1c39032b-...";
{
  flake.lib.mkExt4DataMount = uuid: {
    device = "/dev/disk/by-uuid/${uuid}";
    fsType = "ext4";
    options = [
      "defaults"
      "users"
      "nofail"
      "exec"
    ];
  };
}
