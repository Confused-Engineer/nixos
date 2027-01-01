# Boot loader: `custom.bootloader.type` picks limine (with plymouth, the
# "fancy" boot) or plain systemd-boot. No default, so every host that
# imports this states its loader.
#
# `secureBoot` signs whichever loader is picked: limine signs itself with
# sbctl; systemd-boot is replaced by Lanzaboote (its signed systemd-boot +
# unified kernel images). Both use sbctl's keys in /var/lib/sbctl.
{ inputs, ... }:
{
  flake.modules.nixos.bootloader =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.custom.bootloader;
    in
    {
      # Options only; does nothing unless boot.lanzaboote.enable is set below.
      imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

      options.custom.bootloader = {
        type = lib.mkOption {
          type = lib.types.enum [
            "limine"
            "systemd-boot"
          ];
          description = "`limine` = limine + plymouth pretty boot; `systemd-boot` = plain systemd-boot.";
        };

        secureBoot = lib.mkEnableOption "secure boot (limine: sbctl signing; systemd-boot: Lanzaboote)";
      };

      config = lib.mkMerge [
        {
          # EFI variables are needed regardless of which loader is in use.
          boot.loader.efi.canTouchEfiVariables = true;
        }

        (lib.mkIf (cfg.type == "systemd-boot" && !cfg.secureBoot) {
          boot.loader.systemd-boot.enable = true;
        })

        # Lanzaboote installs its own signed systemd-boot, so plain
        # systemd-boot stays off. Keys: reuses any already in /var/lib/sbctl
        # (sbctl's default, same as limine's secureBoot), generates them on
        # first boot if missing, and enrolls them through systemd-boot only
        # while the firmware is in Setup Mode (a no-op once enrolled).
        (lib.mkIf (cfg.type == "systemd-boot" && cfg.secureBoot) {
          environment.systemPackages = [ pkgs.sbctl ];
          boot.lanzaboote = {
            enable = true;
            pkiBundle = "/var/lib/sbctl";
            autoGenerateKeys.enable = true;
            autoEnrollKeys.enable = true;
          };
        })

        # limine + plymouth + kernel-quiet tweaks.
        (lib.mkIf (cfg.type == "limine") {
          boot = {
            loader.limine = {
              enable = true;
              secureBoot.enable = cfg.secureBoot;
            };

            plymouth = {
              enable = true;
              theme = "circle";
              themePackages = [
                (pkgs.adi1090x-plymouth-themes.override {
                  selected_themes = [ "circle" ];
                })
              ];
            };

            consoleLogLevel = 0;
            kernelParams = [
              "quiet"
              "splash"
              "boot.shell_on_fail"
            ];
          };
        })
      ];
    };
}
