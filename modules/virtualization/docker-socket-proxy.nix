# Read-only view of the container engine's socket on :2375, for homepage's
# Docker widget. POST=0 keeps it read-only; CONTAINERS/SERVICES/TASKS gate
# which endpoints are exposed. https://github.com/Tecnativa/docker-socket-proxy
#
# Works on either container-host engine: with podman, container-host's
# dockerSocket.enable puts the podman socket at /var/run/docker.sock.
{
  flake.modules.nixos.docker-socket-proxy = {
    virtualisation.oci-containers.containers.dockerproxy = {
      autoStart = true;
      image = "ghcr.io/tecnativa/docker-socket-proxy:latest";
      environment = {
        CONTAINERS = "1";
        SERVICES = "1";
        TASKS = "1";
        POST = "0";
      };
      ports = [ "2375:2375" ];
      volumes = [ "/var/run/docker.sock:/var/run/docker.sock:ro" ];
    };
  };
}
