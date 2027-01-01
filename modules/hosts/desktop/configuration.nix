# desktop — main PC: AMD CPU, NVIDIA (GA104) GPU, COSMIC, gaming.
# The rest of this host is split across the other files in this directory,
# each adding to `flake.modules.nixos.desktop`:
#   hardware.nix     generated hardware config
#   data-mounts.nix  extra data disks + TrueNAS share
#   docker-specialisation.nix  `docker` boot-menu specialisation
#   stable-kernel.nix `stable-kernel` boot-menu specialisation (mainline LTS kernel)
#   home.nix         desktop-only home-manager additions for david
{ inputs, self, ... }:
{
  hosts.desktop.channel = "unstable";

  flake.modules.nixos.desktop =
    { pkgs, ... }:
    let
      # The stable channel, for the emulators that are broken or lag behind
      # on unstable. Only this host needs it, so it's imported here rather
      # than as a `pkgs.stable` overlay that every unstable host evaluates.
      stablePkgs = import inputs.nixpkgs {
        inherit (pkgs.stdenv.hostPlatform) system;
        config.allowUnfree = true;
      };
    in
    {
      imports =
        with self.modules.nixos;
        [
          nixpkgs
          attic-cache
          home-manager
          david-workstation

          firefox
          flatpak
          lact
          steam
          eac
          xbox-controller
          headset-arctis-nova-pro
          gpu-nvidia
          bootloader
          cosmic-desktop
          nix-gc
          workstation-base
          yubikey
          system-api
        ]
        ++ [
          # chaotic-nyx: provides pkgs.linuxPackages_cachyos, the default
          # kernel (boot.kernelPackages below). Only imported
          # here, not globally, so other hosts don't pick up its overlay.
          inputs.chaotic.nixosModules.default
        ];

      custom = {
        flatpak = {
          update = true;
          desiredFlatpaks = [
            "com.github.tchx84.Flatseal"
            "com.usebottles.bottles"
            "com.bambulab.BambuStudio"
            "org.freecad.FreeCAD"
            "com.plexamp.Plexamp"
          ];
        };

        # Lanzaboote (signed systemd-boot), not limine: nixos-eac (the `eac`
        # aspect) only supports booting next to Lanzaboote.
        bootloader = {
          type = "systemd-boot";
          secureBoot = true;
        };
      };

      networking.hostName = "desktop";

      boot.kernelModules = [ "ntsync" ];
      boot.kernelPackages = pkgs.linuxPackages_cachyos;
      # Disable auto suspend to prevent the momentary Xbox controller connection drops during play.
      # boot.kernelParams = [ "btusb.enable_autosuspend=0" ];
      # Dont wait for network on boot, maybe boot faster?
      systemd.services.NetworkManager-wait-online.enable = false;

      programs.kdeconnect.enable = true;
      services.tailscale = {
        enable = true;

        # Declare the operator flag with your username
        extraUpFlags = [
          "--operator=david"
        ];
      };

      programs.gamemode = {
        enable = true;
        settings.general = {
          # gamemode negates this: games run at nice -10.
          renice = 10;
          inhibit_screensaver = 1;
          # Valid key for the governor switch (the old `[cpu] governor` key
          # was silently ignored). With amd-pstate-epp this also moves EPP to
          # "performance" while a game runs.
          desiredgov = "performance";
        };
      };
      # gamemode's polkit rule (governor/split-lock helpers) only authorises
      # members of this group; without it gamemoded logged "Not authorized".
      users.users.david.extraGroups = [ "gamemode" ];

      # Kernel module + user daemon for the Razer Basilisk V3 Pro / BlackWidow V3.
      # Re-enabled now that openrazer builds against kernels with module
      # signing (NixOS/nixpkgs#576293); the bare package's user unit failed
      # with 203/EXEC.
      hardware.openrazer = {
        enable = true;
        users = [ "david" ];
      };

      # Don't let the NVIDIA driver evict its shader cache (~/.cache/nvidia)
      # when it passes the size cap, so Heroic/non-Steam games don't
      # recompile shaders (stutter) after the cache rolls over. Trade-off: the
      # cache grows unbounded; delete ~/.cache/nvidia to reclaim space.
      environment.sessionVariables.__GL_SHADER_DISK_CACHE_SKIP_CLEANUP = "1";

      # I/O schedulers: the zen kernel defaults to kyber (NVMe) / bfq (SATA).
      # For SSDs, none/mq-deadline have lower per-request overhead than bfq;
      # helps game/shader-cache loads off the SATA SSDs. Spinning disks (none
      # present today) keep bfq.
      services.udev.extraRules = ''
        ACTION=="add|change", KERNEL=="nvme[0-9]n[0-9]", ATTR{queue/scheduler}="none"
        ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
        ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
      '';

      environment.systemPackages = with pkgs; [
        heroic
        protonup-qt
        r2modman
        polychromatic
        gnome-system-monitor
        easyeffects
        streamcontroller
        vintagestory
        hookshot
        longshot
        openrac

        stablePkgs.pcsx2
        stablePkgs.rpcs3
        stablePkgs.dolphin-emu
      ];

      system.stateVersion = "26.05";
    };
}
