# LACT GPU control daemon, via the upstream NixOS module (package, the
# upstream `lactd` unit, and /etc/lact). `settings` is left empty so the
# GUI can keep writing /etc/lact/config.yaml itself.
{
  flake.modules.nixos.lact = {
    services.lact.enable = true;
  };
}
