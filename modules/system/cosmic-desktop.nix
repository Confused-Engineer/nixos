# COSMIC desktop. Importing the aspect turns it on, like every other aspect.
{ self, ... }:
{
  flake.modules.nixos.cosmic-desktop =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.custom.cosmic-desktop;
    in
    {
      options.custom.cosmic-desktop = {
        strip.enable = lib.mkEnableOption "remove the cosmic-store and other defaults" // {
          default = true;
        };
        nvidiaFix.hibernate = lib.mkEnableOption "STOP/CONT cosmic-osd around suspend (NVIDIA hibernate fix)";
      };

      config = lib.mkMerge [
        {
          services.displayManager.cosmic-greeter.enable = true;
          services.desktopManager.cosmic.enable = true;

          environment.cosmic.excludePackages = lib.mkIf cfg.strip.enable [
            pkgs.cosmic-store
          ];
        }

        (lib.mkIf cfg.nvidiaFix.hibernate {
          systemd = self.lib.mkNvidiaSuspendFix pkgs {
            name = "cosmic";
            binary = "${pkgs.cosmic-osd}/bin/cosmic-osd";
          };
        })
      ];
    };
}
