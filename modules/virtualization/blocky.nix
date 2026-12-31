# Native services.blocky, running as its own systemd unit instead of a
# podman/OCI container -- see modules/virtualization/lxc-host.nix and
# modules/hosts/dns1/configuration.nix for why dns1/dns2 moved off the
# old VM+podman pair onto native Proxmox LXCs. Reasonable for Blocky
# specifically since it only ever sees trusted-zone traffic (Unifi/DMZ/
# Steam prefill forwarding), unlike music-assist which stays on its VM.
{
  flake.modules.nixos.blocky =
    { lib, ... }:
    {
      # networking.useNetworkd (set by proxmox-lxc.nix) defaults
      # services.resolved.enable to true, whose stub listener sits on
      # 127.0.0.53/127.0.0.54:53 -- a specific-address bind that collides
      # with Blocky's wildcard `:53` bind at the kernel level ("address
      # already in use"), even though the addresses don't literally match.
      # Keep resolved itself on (DHCP-learned upstream servers still flow
      # through it), just turn off its stub listener, and repoint
      # /etc/resolv.conf at resolved's non-stub file so this host's own
      # outbound DNS (flake fetches, upgrades) keeps working without going
      # through the now-disabled stub.
      services.resolved.settings.Resolve.DNSStubListener = "no";
      environment.etc."resolv.conf".source = lib.mkForce "/run/systemd/resolve/resolv.conf";

      # NixOS's firewall defaults to dropping anything not explicitly
      # allowed.
      networking.firewall.allowedTCPPorts = [ 53 ];
      networking.firewall.allowedUDPPorts = [ 53 ];

      services.blocky = {
        enable = true;
        settings = {
          ports.dns = 53;

          # Two independent providers, so one being unreachable doesn't
          # take DNS down (Blocky queries upstreams in parallel and uses the
          # fastest healthy answer).
          upstreams.groups.default = [
            "8.8.8.8"
            "1.1.1.1"
          ];

          customDNS = {
            customTTL = "1h";
            filterUnmappedTypes = true;
            mapping = {
              "a5f.org" = "10.87.6.10";
              "lancache.steamcontent.com" = "10.87.10.22";
            };
          };

          conditional = {
            fallbackUpstream = false;
            mapping = {
              internal = "10.87.10.1";
              "." = "10.87.10.1";
              "87.10.in-addr.arpa" = "10.87.10.1";
            };
          };

          blocking = {
            denylists.ads = [
              "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
            ];
            # Only lists defined in `denylists` can be referenced here.
            clientGroupsBlock.default = [ "ads" ];
          };
        };
      };
    };
}
