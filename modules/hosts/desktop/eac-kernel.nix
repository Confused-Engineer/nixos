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
# Secure Boot key enrollment is a one-time manual step, NOT handled by
# this config (desktop already uses Limine's sbctl-based Secure Boot --
# `boot.loader.limine.secureBoot.enable`). Once this specialisation is
# built/switched at least once, run (from a checkout of this flake, with
# the normal, non-eac system still booted):
#   nix run "github:chaotic-cx/nyx/<same rev as flake.lock>#linux_cachyos-eac-bin.enroll"
# This is chaotic-nyx's own enrollment script (pkgs/linux-cachyos-bin/
# enroll.nix + enroll-eac-keys.sh in their repo) -- it appends the
# CachyOS EAC CA to the SAME sbctl-managed `db` desktop's Limine already
# uses (reads /etc/sbctl/sbctl.conf for the existing keydir), so it's an
# *append*, not a Setup Mode wipe/recreate. Safe to re-run; it checks
# `sbctl list-enrolled-keys` first and no-ops if already enrolled. TPM
# 2.0 is already present on this hardware, nothing else to set up there.
{
  flake.modules.nixos.desktop =
    { pkgs, config, lib, ... }:
    {
      specialisation.eac.configuration = {
        system.nixos.tags = [ "eac" ];

        # chaotic.cachyos-eac.enable (from chaotic-nyx's module) already
        # handles, for this specialisation, more completely than a
        # hand-rolled version would:
        #   - boot.kernelPackages = linuxPackages_cachyos-eac-bin (mkDefault)
        #   - the signed systemd-boot loader (boot.loader.systemd-boot.enable)
        #   - the EAC v2 systemd service
        #   - kernel params: lockdown=integrity, module.sig_enforce=1,
        #     intel_iommu=on, iommu.passthrough=0, kexec_load_disabled=1
        #   - security.lsm, including bpf
        #   - assertions that the kernel actually has the required Kconfig
        #     options (EFI_STUB, MODULE_SIG, SECURITY_LOCKDOWN_LSM, etc.)
        # No need to duplicate any of that here.
        chaotic.cachyos-eac.enable = true;

        # chaotic.cachyos-eac.enable sets boot.loader.systemd-boot.enable
        # = true, which can't coexist with this host's normal Limine
        # bootloader ("only one bootloader can be enabled at a time").
        # Disabled here only; the outer (non-eac) system keeps Limine.
        boot.loader.limine.enable = lib.mkForce false;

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
        # specialisation. chaotic.cachyos-eac doesn't touch NVIDIA at
        # all, so this part is genuinely needed, unlike kernelParams above.
        hardware.nvidia.open = lib.mkForce true;
        hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.stable;
        # Pre-Turing (GTX 9xx/10xx) card instead? Swap both of the above for:
        #   hardware.nvidia.open = lib.mkForce false;
        #   hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.legacy_580;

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
