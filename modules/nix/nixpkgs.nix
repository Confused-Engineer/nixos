# nixpkgs/nix settings every host imports: flakes, unfree, and the
# custom-package overlay (modules/pkgs-overlay.nix).
{ self, ... }:
{
  flake.modules.nixos.nixpkgs = {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    nixpkgs = {
      config.allowUnfree = true;
      overlays = [ self.overlays.default ];
    };
  };
}
