# NVIDIA proprietary driver, optionally with PRIME offload (Optimus laptops).
{
  flake.modules.nixos.gpu-nvidia =
    { lib, config, ... }:
    let
      cfg = config.custom.gpu-nvidia;
    in
    {
      options.custom.gpu-nvidia = {
        open = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Use the open kernel modules. Default true (required-ish on Turing+
            RTX cards). Set false for Maxwell/Pascal (GTX 9xx/10xx), which the
            open modules don't support.
          '';
        };

        prime = {
          enable = lib.mkEnableOption "PRIME render offload (Optimus laptops)";
          # No defaults: a wrong bus ID fails silently at runtime, so a PRIME
          # host has to state its own. Only read when prime.enable is set.
          # Read them with `lspci | grep -E 'VGA|3D'`, then convert e.g.
          # 00:02.0 -> "PCI:0:2:0", 01:00.0 -> "PCI:1:0:0".
          intelBusId = lib.mkOption {
            type = lib.types.str;
            example = "PCI:0:2:0";
            description = "Bus ID of the Intel iGPU.";
          };
          nvidiaBusId = lib.mkOption {
            type = lib.types.str;
            example = "PCI:1:0:0";
            description = "Bus ID of the NVIDIA dGPU.";
          };
        };
      };

      config = {
        hardware.graphics.enable = true;
        services.xserver.videoDrivers = [ "nvidia" ];

        hardware.nvidia = {
          modesetting.enable = true;
          powerManagement.enable = true;
          # Fine-grained PM powers the dGPU down when idle — wanted on offload
          # laptops, off on the always-on desktop.
          powerManagement.finegrained = cfg.prime.enable;
          inherit (cfg) open;
          nvidiaSettings = true;
          package =
            if cfg.open then
              config.boot.kernelPackages.nvidiaPackages.latest
            else
              config.boot.kernelPackages.nvidiaPackages.legacy_580;

          prime = lib.mkIf cfg.prime.enable {
            offload.enable = true;
            offload.enableOffloadCmd = true; # provides `nvidia-offload` wrapper
            intelBusId = cfg.prime.intelBusId;
            nvidiaBusId = cfg.prime.nvidiaBusId;
          };
        };

        # Load NVIDIA modules in the initrd so the DRM device is fully registered
        # before greetd starts. Without this, cosmic-comp races against nvidia-drm
        # loading, fails to open /dev/dri/card0 (simpledrm, which gets evicted), and
        # greetd hits its restart limit before /dev/dri/card1 (nvidia-drm) appears.
        boot.initrd.kernelModules = [
          "nvidia"
          "nvidia_modeset"
          "nvidia_uvm"
          "nvidia_drm"
        ];
      };
    };
}
