# g5-5587's extra ext4 data disk (self.lib.mkExt4DataMount, which sets
# `nofail` so a missing disk never blocks boot).
{
  self,
  ...
}:
{
  flake.modules.nixos.g5-5587 = {
    fileSystems."/media/Data" = self.lib.mkExt4DataMount "8fdd7324-08d5-4524-a578-2c0a1b0b6772";
  };
}
