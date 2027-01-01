# nixpkgs/nix settings every host imports: flakes, unfree, the
# custom-package overlay (modules/packages.nix), and `pkgs.stable`.
{ inputs, self, ... }:
{
  flake.modules.nixos.nixpkgs = {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    nixpkgs = {
      config = {
        allowUnfree = true;
      };
      overlays = [
        # Exposes the stable channel as `pkgs.stable` (the unstable-based
        # hosts use it to reach across channels, e.g. `pkgs.stable.pcsx2`).
        # Inherits allowUnfree so that works without surprises.
        (_final: prev: {
          stable = import inputs.nixpkgs {
            inherit (prev.stdenv.hostPlatform) system;
            config.allowUnfree = true;
          };
        })
        self.overlays.default
      ];
    };
  };
}
