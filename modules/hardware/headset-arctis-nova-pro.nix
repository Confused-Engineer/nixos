# SteelSeries Arctis Nova Pro Wireless (USB 1038:12e0, the base station/DAC).
#
# No pipewire/alsa-ucm profile set ships for this device, so ACP falls back to
# default.conf and probes every mapping at login. That probe is flaky on this
# base station: when `front:N` fails to open, only the fallback mappings are
# left and fallbacks never pair into a duplex profile. The card then offers
# just "Stereo Output", "Mono Input" or "Pro Audio", never output + mic
# together. Pro Audio does carry the mic, but as an unpositioned AUX0 channel
# that gets wired only to the left input of stereo consumers (EasyEffects,
# Discord). The right channel is silent, so the mic sounds quiet and lopsided.
#
# This pins a small profile set that opens hw:N,0,0 directly (the path that
# probes reliably) and declares the duplex profile explicitly: a stereo sink
# plus a properly MONO-mapped mic source.
{
  flake.modules.nixos.headset-arctis-nova-pro =
    { pkgs, ... }:
    let
      profileSet = pkgs.writeText "arctis-nova-pro-wireless.conf" ''
        [General]
        auto-profiles = no

        [Mapping analog-stereo]
        description = Analog Stereo
        device-strings = hw:%f,0,0
        channel-map = left,right
        paths-output = analog-output
        direction = output
        priority = 15

        [Mapping analog-mono]
        description = Mono Microphone
        device-strings = hw:%f,0,0
        channel-map = mono
        paths-input = analog-input-mic
        direction = input
        priority = 15

        [Profile output:analog-stereo+input:analog-mono]
        description = Headset (Stereo Output + Mono Mic)
        output-mappings = analog-stereo
        input-mappings = analog-mono
        priority = 100

        [Profile output:analog-stereo]
        description = Stereo Output only
        output-mappings = analog-stereo
        priority = 50
      '';
    in
    {
      # WirePlumber applies monitor.alsa.rules before it creates the SPA
      # device, so ACP reads device.profile-set (an absolute path is accepted).
      services.pipewire.wireplumber.extraConfig."51-arctis-nova-pro-wireless" = {
        "monitor.alsa.rules" = [
          {
            matches = [
              {
                "device.vendor.id" = "0x1038";
                "device.product.id" = "0x12e0";
              }
            ];
            actions.update-props."device.profile-set" = "${profileSet}";
          }
        ];
      };
    };
}
