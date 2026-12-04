# EAC Linux v2 boot-menu specialisation for desktop. Separate from
# cachyos-kernel.nix on purpose -- Fortnite (and anything else that adopts
# EAC v2) needs a specific signed kernel + signed bootloader + signed
# NVIDIA driver combo, not just "any CachyOS kernel." Pick "eac" in the
# limine menu, or switch live with:
#   sudo /run/current-system/specialisation/eac/bin/switch-to-configuration test
#
# Rapidly moving target (EAC v2/Fortnite on Linux only went beta
# 2026-12-02) -- expect this file to need rework as chaotic-nyx's
# cachyos-eac module and CachyOS's own EAC kernel package evolve. No PR
# yet on purpose.
#
# What's NOT handled here and needs doing on the actual hardware, outside
# this config: enabling Secure Boot in firmware with the CachyOS key
# enrolled as a trusted MOK, and confirming a working TPM 2.0 + measured
# boot. Nix can declare the software side; it can't flip firmware
# settings or verify a physical TPM.
{
  flake.modules.nixos.desktop =
    { pkgs, config, lib, ... }:
    {
      specialisation.eac.configuration = {
        system.nixos.tags = [ "eac" ];

        # Signed kernel, built+signed by CachyOS upstream (not locally --
        # a locally-signed kernel is in your own trust db, which EAC does
        # not recognise; see CachyOS wiki's EAC page).
        boot.kernelPackages = lib.mkForce pkgs.linuxPackages_cachyos-eac-bin;

        # Signed systemd-boot loader + the EAC v2 systemd service,
        # provided by chaotic-nyx's "default" module (already imported
        # for this host in configuration.nix for linuxPackages_cachyos;
        # cachyos-eac's options are bundled into that same module, no
        # extra import needed -- confirmed via `nix eval
        # .#nixosConfigurations.desktop.options.chaotic.cachyos-eac`).
        chaotic.cachyos-eac.enable = true;

        # Desktop's gpu-nvidia.nix defaults to open=true (Turing+ cards).
        # The *signed* open driver build lives under this kernel's own
        # nvidiaPackages, named by branch ("stable"/"production"), not
        # "open"/"latest" like the regular unsigned driver uses --
        # confirmed via `nix eval
        # ...linuxPackages_cachyos-eac-bin.nvidiaPackages` ->
        # ["legacy_580" "production" "stable"]. Your regular NVIDIA
        # driver build is unsigned and will NOT load under this
        # specialisation's lockdown mode (DKMS/locally-built modules are
        # explicitly rejected per CachyOS's EAC docs) -- this is a
        # second, EAC-specific driver build, scoped only to this
        # specialisation.
        hardware.nvidia.open = lib.mkForce true;
        hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.stable;
        # Pre-Turing (GTX 9xx/10xx) card instead? Swap both of the above for:
        #   hardware.nvidia.open = lib.mkForce false;
        #   hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.legacy_580;

        boot.kernelParams = [ "lockdown=integrity" ];
        security.protectKernelImage = true; # disables kexec (kernel.kexec_load_disabled)

        # chaotic.cachyos-eac.enable installs its own SIGNED systemd-boot
        # loader (part of what EAC actually trusts) -- can't coexist with
        # this host's normal Limine bootloader at the same time. Disabled
        # here only; the outer (non-eac) system keeps Limine as-is.
        boot.loader.limine.enable = lib.mkForce false;

        # openrazer's kernel module is also out-of-tree/DKMS-style, so it's
        # unsigned -- same class of problem as the regular NVIDIA driver,
        # and genuinely incompatible with this kernel's lockdown mode, not
        # just an eval-time inconvenience. Off for this specialisation only.
        hardware.openrazer.enable = lib.mkForce false;

        # Same story for xpadneo (Xbox controller driver, also out-of-tree).
        # The Xbox controller still works as a generic HID gamepad without
        # it, just without xpadneo's extra rumble/battery/button features.
        hardware.xpadneo.enable = lib.mkForce false;
      };
    };
}
