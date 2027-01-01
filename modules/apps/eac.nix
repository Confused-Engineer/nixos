# Easy Anti-Cheat Linux v2 (Fortnite) via jaxxen-dev/nixos-eac.
#
# Every rebuild also builds a second "EAC system" from this host's config,
# with CachyOS's signed EAC kernel, its signed nvidia-open modules and the
# matching NVIDIA userspace swapped in (plus lockdown=integrity,
# module.sig_enforce=1, the IOMMU/kexec/LSM settings). It is NOT a
# specialisation: Lanzaboote never lists it. The regular boot stays
# Lanzaboote's. To play:
#   sudo eac-setup   # once: appends the CachyOS EAC CA to db (autoEnrollKeys
#                    # below does the same on boot once Secure Boot is on)
#   sudo eac-boot    # each time: one-shot reboot into the EAC system
#   eac-status       # CachyOS's checker, run it in either boot
# In the EAC boot, rebuild with `nixos-rebuild boot`, never `switch` (the
# NVIDIA userspace differs and programs fall back to CPU rendering).
#
# Requires custom.bootloader = { type = "systemd-boot"; secureBoot = true; }
# (Lanzaboote); nixos-eac asserts it. Docs:
# https://github.com/jaxxen-dev/nixos-eac
{ inputs, ... }:
{
  flake.modules.nixos.eac =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.nixos-eac.nixosModules.default ];

      eac = {
        # Off in the host's specialisations (docker, stable-kernel, ...):
        # each would otherwise build its own extra EAC system, and one that
        # overrides boot.kernelPackages with mkForce conflicts with the EAC
        # system's mkForce outright. Play from the default boot. The EAC
        # system itself is built like a specialisation (isSpecialisation is
        # true there too), hence the isEacSystem case.
        enable = config.eac.isEacSystem || !config.isSpecialisation;
        autoEnrollKeys.enable = true;
      };

      # Out-of-tree modules aren't signed by CachyOS and can't load under
      # module.sig_enforce, so turn their features off in the EAC system
      # only rather than leaving failed module loads/units behind. The
      # controller still works as a generic gamepad without xpadneo.
      # mkForce: hosts set these with plain assignments.
      hardware = lib.mkIf config.eac.isEacSystem {
        openrazer.enable = lib.mkForce false;
        xpadneo.enable = lib.mkForce false;
      };

      # Epic's native Linux launcher (Preview), which installs/runs Fortnite
      # and installs EAC's service into /usr on first launch. Installed in
      # both boots; the game itself only passes EAC in the EAC boot.
      environment.systemPackages = [ pkgs.epic-games-launcher ];
    };
}
