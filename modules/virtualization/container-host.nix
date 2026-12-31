# A headless, root-only, container-only Proxmox VM: every VM server host
# imports this (together with proxmox-vm). The shared server settings come
# from server-base; this adds the container engine and the cloud-init
# plumbing for server-template clones. Host files keep only what's actually
# per-host: networking.hostName, extra aspects, and containers.nix.
{ self, ... }:
{
  flake.modules.nixos.container-host =
    { lib, config, ... }:
    let
      cfg = config.custom.container-host;
    in
    {
      imports = with self.modules.nixos; [
        boot
        server-base
      ];

      options.custom.container-host.engine = lib.mkOption {
        type = lib.types.enum [
          "podman"
          "docker"
        ];
        default = "podman";
        description = ''
          Container engine behind oci-containers. Podman everywhere except
          where something needs the real Docker daemon — e.g. Docker Swarm
          on the nixswarm-* hosts (see swarm-node.nix), which podman can't do.
        '';
      };

      config = {
        # UEFI + systemd-boot — give the VM an OVMF/EFI disk in Proxmox.
        custom.boot.loader = "systemd-boot";

        # oci-containers defaults to the podman backend (stateVersion >= 22.05),
        # which speaks the Docker API over its own socket rather than
        # /var/run/docker.sock. dockerSocket.enable symlinks the podman socket
        # to that path so Docker-oriented images (portainer, docker-socket-
        # proxy) keep working unmodified.
        virtualisation.podman.dockerSocket.enable = cfg.engine == "podman";

        # Weekly `podman system prune`, so image/layer churn from updating
        # containers doesn't accumulate forever.
        virtualisation.podman.autoPrune.enable = cfg.engine == "podman";

        # Docker variant of the above: the real daemon owns
        # /var/run/docker.sock, weekly `docker system prune` for the same churn.
        virtualisation.docker = lib.mkIf (cfg.engine == "docker") {
          enable = true;
          autoPrune.enable = true;
        };
        virtualisation.oci-containers.backend = cfg.engine;

        # systemd-nspawn/machinectl containers — a separate subsystem from the
        # podman containers these hosts actually run; nothing here uses it.
        boot.enableContainers = false;

        # cloud-init renders networkd config from Proxmox-supplied metadata per
        # clone, so networkd (not the scripted dhcpcd backend) has to own it.
        networking.useNetworkd = true;
        services.cloud-init = {
          enable = true;
          network.enable = true;
        };
      };
    };
}
