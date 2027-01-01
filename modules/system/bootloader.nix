# Boot loader: `custom.bootloader.type` picks limine (with plymouth, the
# "fancy" boot) or plain systemd-boot. No default, so every host that
# imports this states its loader.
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
      options.custom.bootloader = {
        type = lib.mkOption {
          type = lib.types.enum [
            "limine"
            "systemd-boot"
          ];
          description = "`limine` = limine + plymouth pretty boot; `systemd-boot` = plain systemd-boot.";
        };

        secureBoot = lib.mkEnableOption "secure boot (limine only)";
      };

      config = lib.mkMerge [
        {
          assertions = [
            {
              assertion = cfg.secureBoot -> cfg.type == "limine";
              message = "custom.bootloader.secureBoot is only supported with type = \"limine\".";
            }
          ];

          # EFI variables are needed regardless of which loader is in use.
          boot.loader.efi.canTouchEfiVariables = true;
        }

        (lib.mkIf (cfg.type == "systemd-boot") {
          boot.loader.systemd-boot.enable = true;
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
