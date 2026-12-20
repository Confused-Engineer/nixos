# Docker Swarm node: nixswarm-1/2/3 all import this, replacing the Ubuntu
# Swarm-1/2/3 VMs. Three things on top of container-host:
#   - the real Docker daemon instead of podman (Swarm is Docker-only)
#   - the shared NFS config share from swarm-nfs, mounted on every node so a
#     service can land on any of them and find its bind mounts
#   - keepalived holding a floating VIP, so clients and Traefik point at one
#     address that survives a node going down. Per-host files only pick
#     `vip.priority`: highest live node holds it, and it moves back to the
#     highest one once that returns (VRRP preemption).
#
# Joining the swarm itself is imperative and one-off — NixOS only gets the
# daemon and ports ready. On nixswarm-1: `docker swarm init
# --advertise-addr <its IP>`, then `docker swarm join-token manager` and run
# the printed join command on nixswarm-2 and -3 (three managers keeps Raft
# quorum with one node down).
{ config, ... }:
let
  inherit (config) sshKeys;
in
{
  flake.modules.nixos.swarm-node =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      cfg = config.custom.swarm-node;
    in
    {
      options.custom.swarm-node = {
        vip = {
          address = lib.mkOption {
            type = lib.types.str;
            default = "10.87.6.10/24";
            description = "Floating IP (with prefix) shared by the swarm nodes.";
          };

          priority = lib.mkOption {
            type = lib.types.ints.between 1 254;
            description = "VRRP priority; the highest live node holds the VIP.";
          };

          interface = lib.mkOption {
            type = lib.types.str;
            # What the NIC comes up as on the existing server-template clones.
            # Check with `ip -br link` if a clone differs.
            default = "eth0";
            description = "Interface VRRP runs on and the VIP gets added to.";
          };
        };
      };

      config = {
        custom.container-host.engine = "docker";

        # Let the Hermes agent on the desktop SSH in (root-only hosts, see
        # container-host). Merges with the david keys container-host sets.
        users.users.root.openssh.authorizedKeys.keys = sshKeys.hermes;

        # Swarm control plane + overlay networking between nodes:
        # 2377 cluster management, 7946 node gossip, 4789 VXLAN data plane.
        # Ingress-published service ports don't need opening here — Docker's
        # routing mesh DNATs them in its own iptables chains ahead of nixos-fw.
        # The exceptions are Traefik (80/443) and Blocky (53), published in
        # `mode: host`, which go through nixos-fw like any local listener.
        # Traefik is host-mode because containers on the VIP-holding node
        # can't reach the ingress mesh through its own IP: the DNAT sends them
        # back out docker_gwbridge, where Docker's icc=false rule drops them.
        networking.firewall = {
          allowedTCPPorts = [
            53
            80
            443
            2377
            7946
          ];
          allowedUDPPorts = [
            53
            7946
            4789
          ];
        };

        # Same fix as blocky.nix on dns1/dns2: resolved's stub listener on
        # 127.0.0.53:53 collides with Blocky's host-mode wildcard :53 bind.
        # Keep resolved, drop the stub, point resolv.conf at its non-stub file.
        services.resolved.settings.Resolve.DNSStubListener = "no";
        environment.etc."resolv.conf".source = lib.mkForce "/run/systemd/resolve/resolv.conf";

        # Same options as the old nodes' fstab line. `hard` so a swarm-nfs blip
        # stalls I/O and resumes rather than handing containers EIO mid-write.
        # nofail keeps an NFS outage from dropping boot into emergency mode;
        # docker waits on the mount below instead.
        fileSystems."/mnt/configs" = {
          device = "10.87.6.20:/mnt/configs";
          fsType = "nfs";
          options = [
            "rw"
            "nconnect=16"
            "tcp"
            "hard"
            "intr"
            "timeo=600"
            "retrans=2"
            "rsize=524288"
            "wsize=524288"
            "nofail"
          ];
        };

        # Don't let Docker start tasks against an empty local /mnt/configs if
        # the share isn't mounted — they'd write their config onto this VM's
        # root disk and come up looking freshly installed.
        systemd.services.docker.unitConfig.RequiresMountsFor = [ "/mnt/configs" ];

        services.keepalived = {
          enable = true;
          openFirewall = true; # VRRP (IP proto 112) between the nodes
          # Silences the "script_security not enabled" warning; the check
          # scripts live in the read-only /nix/store, so they already pass it.
          enableScriptSecurity = true;

          # Give up the VIP if this node's Traefik or Blocky stops answering,
          # so the domain and DNS follow a node that can actually serve them.
          # Both are host-mode, so each node checks its own local task. A dead
          # Docker daemon fails both checks, which covers the old docker check.
          # The module doesn't create its default `keepalived_script` user, so
          # run as nobody.
          vrrpScripts = {
            # Any HTTP response (even Traefik's 404 for a bare IP) counts as up;
            # curl only fails on no connection or timeout.
            traefik = {
              script = "${pkgs.curl}/bin/curl -sk -o /dev/null --max-time 2 https://127.0.0.1/";
              interval = 2;
              timeout = 3;
              fall = 2;
              rise = 2;
              user = "nobody";
              group = "nogroup";
            };

            # a5f.org is a Blocky customDNS mapping, answered locally, so an
            # upstream (8.8.8.8 etc.) outage doesn't bounce the VIP around.
            # dig exits 0 on SERVFAIL, hence checking for a non-empty answer.
            blocky = {
              script = toString (
                pkgs.writeShellScript "check-blocky" ''
                  [ -n "$(${pkgs.dnsutils}/bin/dig +short +time=1 +tries=1 @127.0.0.1 a5f.org)" ]
                ''
              );
              interval = 2;
              timeout = 3;
              fall = 2;
              rise = 2;
              user = "nobody";
              group = "nogroup";
            };
          };

          vrrpInstances.swarm = {
            interface = cfg.vip.interface;
            # Everyone starts BACKUP and priority decides; preemption hands the
            # VIP back to the highest-priority node once it's healthy again.
            state = "BACKUP";
            # Must be unique among VRRP groups on this VLAN.
            virtualRouterId = 30;
            priority = cfg.vip.priority;
            virtualIps = [ { addr = cfg.vip.address; } ];
            trackScripts = [
              "traefik"
              "blocky"
            ];
          };
        };
      };
    };
}
