{
  flake.modules.nixos.nextcloud = {
    virtualisation.oci-containers.containers = {
      # Nextcloud AIO mastercontainer, ported from the old docker-compose.yml.
      # The attribute name becomes the container name, and AIO requires it to
      # be exactly `nextcloud-aio-mastercontainer`; likewise the volume name
      # `nextcloud_aio_mastercontainer` and its /mnt/docker-aio-config target
      # are fixed by AIO's built-in backup. Don't rename either.
      # https://github.com/nextcloud/all-in-one/blob/main/compose.yaml
      #
      # Updates go through the AIO interface (it pulls :latest and recreates
      # itself via watchtower), so `pull` stays at the default "missing": a
      # NixOS restart must not update the mastercontainer behind AIO's back.
      nextcloud-aio-mastercontainer = {
        autoStart = true;
        image = "ghcr.io/nextcloud-releases/all-in-one:latest";
        ports = [
          # AIO admin interface. 80/8443 stay unpublished: Traefik terminates
          # TLS and talks to apache on APACHE_PORT instead.
          "8080:8080"
        ];
        volumes = [
          "nextcloud_aio_mastercontainer:/mnt/docker-aio-config"
          "/var/run/docker.sock:/var/run/docker.sock:ro"
        ];
        environment = {
          # Behind Traefik on another host: apache listens on 11000 on all
          # interfaces. https://github.com/nextcloud/all-in-one/blob/main/reverse-proxy.md
          APACHE_PORT = "11000";
          APACHE_IP_BINDING = "0.0.0.0";
          # The data disk (configuration.nix). Never change this after AIO's
          # first install, and keep it identical to the old instance so a borg
          # restore lands in the same place.
          NEXTCLOUD_DATADIR = "/mnt/ncdata";
          NEXTCLOUD_UPLOAD_LIMIT = "75G";
        };
        extraOptions = [
          # compose `init: true`
          "--init"
          # The homepage widget's API token lives on the host, not in this
          # public repo: one `homepage.widget.key=<token>` line in
          # /etc/nextcloud-aio.labels (created empty by tmpfiles below, so a
          # missing token only blanks the widget instead of failing the unit).
          "--label-file=/etc/nextcloud-aio.labels"
        ];
        labels = {
          "homepage.group" = "Data Management";
          "homepage.name" = "Nextcloud";
          "homepage.icon" = "si-nextcloud-#0082C9";
          "homepage.href" = "https://nc.a5f.org";
          "homepage.description" = "An Alternative to Google Drive";
          "homepage.weight" = "1";

          "homepage.widget.type" = "nextcloud";
          "homepage.widget.url" = "https://nc.a5f.org";
          "homepage.widget.fields" = ''["freespace"]'';
        };
      };

      # Read-only Docker API for homepage's Docker widget, same as
      # server-template: POST=0 keeps it read-only, CONTAINERS/SERVICES/TASKS
      # gate which endpoints are exposed. https://github.com/Tecnativa/docker-socket-proxy
      dockerproxy = {
        autoStart = true;
        image = "ghcr.io/tecnativa/docker-socket-proxy:latest";
        environment = {
          CONTAINERS = "1";
          SERVICES = "1";
          TASKS = "1";
          POST = "0";
        };
        ports = [
          "2375:2375"
        ];
        volumes = [
          "/var/run/docker.sock:/var/run/docker.sock:ro"
        ];
      };
    };

    # `f` creates the file (0600, empty) only if it's missing and never
    # touches an existing one, so the token survives rebuilds.
    systemd.tmpfiles.rules = [
      "f /etc/nextcloud-aio.labels 0600 root root -"
    ];
  };
}
