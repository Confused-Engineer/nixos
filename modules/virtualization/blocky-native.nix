# Native services.blocky, for the trusted-zone-only hosts that don't need
# dns1/dns2's podman/VM wrapper (see modules/virtualization/blocky.nix for
# that version, and modules/hosts/lxc-blocky-1 for why these are separate).
# Same upstreams/customDNS/conditional/blocking config as the podman
# version, just expressed as the native module's settings attrset instead
# of a hand-written YAML heredoc -- keep the two in sync by hand if either
# changes, since dns1/dns2 deliberately keep running the podman version
# until these prove out and the VMs get deprovisioned.
{
  flake.modules.nixos.blocky-native =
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

          upstreams.groups.default = [ "8.8.8.8" ];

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
            clientGroupsBlock.default = [
              "ads"
              "malware"
            ];
          };
        };
      };
    };
}
