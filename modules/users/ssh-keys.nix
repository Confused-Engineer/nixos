# Authorized SSH keys, kept in one place so rotating a key is a one-file edit.
# Read from any module as `config.sshKeys.<person>` (top-level flake-parts
# config, not a NixOS option — see container-host.nix and the hermes host).
#
# These keys are NOT secret (public keys), but centralizing them avoids the
# duplication of pasting the same key into every per-machine config.
{ lib, ... }:
{
  options.sshKeys = lib.mkOption {
    type = lib.types.attrsOf (lib.types.listOf lib.types.str);
    default = { };
    description = "Authorized SSH public keys, per person.";
  };

  config.sshKeys.david = [
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDFpKE1DjAc7J+2cJuns84/gZIpNxbch1oYh/UeYbiiDbTMVGMMh8KGCKAhrJ9LO1aEyZxcfBlA2KyMRSnam4GUPGv4M+a9f0j/Bxs0m8Lwc+wWKMMuKhkJrGn8nKZUO7gjRUZevUFGvIe2lOp3L5RggPNewQ4hpLmn4Uf2Ywh8n6bdUZDAEdd4ut9IgRKFr9bQsLvgMA3cD7Ot66rbkplPvTmIuV4Qo8W8E3l2VpH6UHAl0nwpkDCOYEnSe32iSuewygGb13ZRa6jrEbrsLmI5pPfMitNGNVGnEPpKBC/dw8MJ4p8e302TJKNpnizHXnwPvxIT1D+/kygj8ob0D2YlySfI5bNeuXcZS86cthtI5Y0LDZqngQgsOr3mIIBl0dAxV44ytyqdVYqtoXgND4MvEHy+ur7QEEuWK7gZMh/g1yjllFV15chfnudlJqz7zS6lGA8drF58Sl5ipNQrCw56pT3vJs2eCtLagP16BCKm60ciSEL88QMxFqH3oGi1tn8= david"
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC1HxS3MUEqEsTRSoHaFjMoHZme0Na9BpCH4fjtNyp3s2OtOC5u335QRGkeGyMZW5QDVWkEpfyL1+TB097mGP2akeVitv7A47p4ErGqogM8oWtZywzANz8t7G6VgIOvp1Qdi9Q5nQSQuaFrS6SCE4SWpuTYlzvy40hFIn884NivMfCOJpQAShMrQgDgC9R/xK852O10AptX0nc0qVzSraya8KmIDFpOgdbPonpDPSaaUbo7u4RDs7lXn6YdwxvqhtQw/inydvkBi0SmFSTnjci9xVrJsVjjYwPn50HJhAhe/Z9v1ZbW8mSYw0merrgAGn3HNBR6GlQnujw0Ejlov4KKq1Px5RjrIUp9yb4UCaENf1w2wMhezrlouuWKbehQwrx5+9ltJLRy7lU5jlv7AJDYcyvkt3bzVXqtPsMtNsxD7Aa6ivkokOefnj+5CyE5IdgBOE3JoHtDjdlkhDy3hAPurTwBcAe103jjI+cGTMn0Blf2FX4KPeqS85UmS2UC0f8= david"
  ];

  # Hermes agent on the desktop (runs as david), for managing the swarm VMs.
  config.sshKeys.hermes = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGj+81qdR84oyet+DOctDjnFuU/RZUagPFsivVQUhEuK hermes@david-workstation"
  ];
}
