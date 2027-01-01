# Home-manager as a NixOS module, with david's core home (users/david.nix,
# homeManager.david-base) on every host that imports it. Workstations add
# the full desktop home with the `david-workstation` aspect; hosts that want
# more for david add it themselves, e.g. modules/hosts/desktop/home.nix:
#   home-manager.users.david = { ... };
{ inputs, self, ... }:
{
  flake.modules.nixos.home-manager = {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "backup";

      users.david.imports = [ self.modules.homeManager.david-base ];
    };
  };
}
