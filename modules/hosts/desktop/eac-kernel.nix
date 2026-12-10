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
#
# IMPORTANT structural note: chaotic.cachyos-eac.enable MUST be set at
# the top level of this host's config (sibling to specialisation.eac,
# not nested inside it). chaotic-nyx's own module (modules/nixos/
# cachyos-eac.nix in their repo) is what DEFINES
# specialisation.eac.configuration itself (kernel, kernelParams,
# security.lsm, the EAC systemd service) -- setting
# chaotic.cachyos-eac.enable from *inside* specialisation.eac.configuration
# instead just creates a second, nested, inert specialisation option
# that NixOS silently never builds or merges with the outer one. Found
# this the hard way: nix eval showed the toplevel building fine either
# way (no assertion/type error), but a direct check of
# config.specialisation.eac.configuration.security.lsm came back as
# nixpkgs' own plain default (["landlock" "yama" "bpf"]) instead of
# chaotic's intended (["landlock" "lockdown" "yama" "integrity" "bpf"]),
# and systemd.services.easyanticheat_eos didn't exist at all --
# confirming chaotic's whole payload was silently inert. Eval alone
# doesn't catch this; you have to check specific option VALUES, not
# just that the derivation resolves.
#
# The other structural consequence: chaotic.cachyos-eac.enable ALSO sets
# boot.loader.systemd-boot.enable = true and systemd.package at the
# SAME (outer, non-specialisation) level -- which would switch the
# NORMAL/non-eac boot off Limine if left alone. Countered below with an
# explicit mkForce back to Limine for the outer system only; the "eac"
# specialisation itself still gets chaotic's signed systemd-boot via its
# own specialisation.eac.configuration payload, which isn't touched by
# this override (specialisations get their own separate evaluation).
{
  flake.modules.nixos.desktop =
    { pkgs, config, lib, ... }:
    {
      chaotic.cachyos-eac.enable = true;

      # Keep Limine as the normal/outer system's bootloader -- chaotic's
      # module's boot.loader.systemd-boot.enable = true (plain, priority
      # 100) only applies here, not inside the specialisation. Our
      # fancy-boot setup already enables Limine (custom.boot.fancy.enable
      # in configuration.nix); mkForce (priority 50) just needs to win
      # against chaotic's plain assignment for the outer system.
      boot.loader.systemd-boot.enable = lib.mkForce false;

      specialisation.eac.configuration = {
        system.nixos.tags = [ "eac" ];

        # chaotic.cachyos-eac sets this itself, but only via mkDefault
        # (priority 1000) -- desktop's own latest-kernel.nix sets
        # boot.kernelPackages as a plain (priority 100) assignment for
        # the outer system, which specialisations inherit, and plain
        # beats mkDefault. Without this override the "eac" specialisation
        # silently kept the normal (unsigned, wrong-Kconfig) kernel and
        # chaotic's own CONFIG_EFI_STUB/MODULE_SIG/etc assertions failed
        # against it. mkForce (priority 50) guarantees this wins.
        boot.kernelPackages = lib.mkForce pkgs.linuxPackages_cachyos-eac-bin;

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
        # all, so this part is genuinely needed.
        hardware.nvidia.open = lib.mkForce true;
        hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.stable;
        # Pre-Turing (GTX 9xx/10xx) card instead? Swap both of the above for:
        #   hardware.nvidia.open = lib.mkForce false;
        #   hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.legacy_580;

        # chaotic.cachyos-eac's own kernelParams (lib.mkAfter) already
        # covers lockdown=integrity, module.sig_enforce=1,
        # iommu.passthrough=0, intel_iommu=on, sysctl.kernel.kexec_load_disabled=1.
        # This host is an AMD Ryzen 7 3700X, not Intel, so that
        # `intel_iommu=on` is a harmless no-op here -- it doesn't turn on
        # AMD-Vi. EAC's own requirement is just "IOMMU on, passthrough
        # off" (passthrough=0 is vendor-agnostic, already covered), so
        # add the AMD-specific switch explicitly rather than relying on
        # "AMD-Vi is usually on by default once enabled in firmware"
        # being true on this particular board. mkAfter here combines
        # with chaotic's own mkAfter list rather than replacing it.
        boot.kernelParams = lib.mkAfter [ "amd_iommu=on" ];

        # openrazer's kernel module is also out-of-tree/DKMS-style, so it's
        # unsigned -- same class of problem as the regular NVIDIA driver,
        # and genuinely incompatible with this kernel's lockdown mode, not
        # just an eval-time inconvenience. Off for this specialisation only.
        hardware.openrazer.enable = lib.mkForce false;

        # Same story for xpadneo (Xbox controller driver, also out-of-tree).
        # The Xbox controller still works as a generic HID gamepad without
        # it, just without xpadneo's extra rumble/battery/button features.
        hardware.xpadneo.enable = lib.mkForce false;

        # The actual way to install/launch Fortnite: Epic's own new
        # native-Linux launcher (Preview), packaged in nixpkgs as
        # epic-games-launcher (unfree). Runs the Windows Fortnite build
        # via its bundled GE-Proton. Matches chaotic-nyx's own documented
        # "Fortnite" setup for this exact specialisation pattern.
        nixpkgs.config.allowUnfreePackages = [ "epic-games-launcher" ];
        environment.systemPackages = [ pkgs.epic-games-launcher ];
      };
    };
}
