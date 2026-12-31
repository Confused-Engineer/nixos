# Turns `hosts.<name>` into `flake.nixosConfigurations.<name>`, built from
# the host module `flake.modules.nixos.<name>` on the chosen nixpkgs
# channel. A host file declares just
#   hosts.<name>.channel = "unstable";   # or leave the default, "stable"
# plus its `flake.modules.nixos.<name>`.
{
  lib,
  config,
  inputs,
  self,
  ...
}:
{
  options.hosts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.channel = lib.mkOption {
          type = lib.types.enum [
            "stable"
            "unstable"
          ];
          default = "stable";
          description = ''
            `stable` = inputs.nixpkgs (servers), `unstable` =
            inputs.nixpkgs-unstable (workstations and hermes, which track
            home-manager and the hermes-agent module).
          '';
        };
      }
    );
    default = { };
    description = "Every machine in this flake.";
  };

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: host:
    let
      nixpkgs = if host.channel == "unstable" then inputs.nixpkgs-unstable else inputs.nixpkgs;
    in
    nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [ self.modules.nixos.${name} ];
    }
  ) config.hosts;
}
