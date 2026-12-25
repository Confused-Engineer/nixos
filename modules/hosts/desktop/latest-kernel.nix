# Mainline latest kernel for desktop. A boot-menu specialisation that inherits
# the whole host config but swaps the default CachyOS kernel (chaotic-nyx, see
# configuration.nix) for nixpkgs' linuxPackages_latest, to tell a
# CachyOS-specific regression apart from an upstream one. Pick the
# "latest-kernel" entry in the limine menu, or switch live with:
#   sudo /run/current-system/specialisation/latest-kernel/bin/switch-to-configuration test
{
  flake.modules.nixos.desktop =
    { pkgs, lib, ... }:
    {
      specialisation.latest-kernel.configuration = {
        system.nixos.tags = [ "latest-kernel" ];
        boot.kernelPackages = lib.mkForce pkgs.linuxPackages_latest;
      };
    };
}
