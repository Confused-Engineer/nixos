# SteelSeries Arctis Nova Pro Wireless (USB 1038:12e0, the base station/DAC).
#
# No pipewire/alsa-ucm profile set ships for this device, so ACP falls back to
# default.conf and probes every mapping by opening the PCM. On desktop that
# probe races another PipeWire: david lingers, so his user PipeWire starts at
# boot alongside the cosmic-greeter session's, and the greeter's instance holds
# the USB PCM open. Every probe open fails, leaving only "Off" and "Pro Audio".
# Pro Audio does carry the mic, but as an unpositioned AUX0 channel that is
# wired only to the left input of stereo consumers (EasyEffects, Discord), so
# the mic sounds quiet and lopsided.
#
# This pins a small profile set with the duplex profile declared explicitly
# (a stereo sink plus a MONO-mapped mic on hw:N,0,0) and `skip-probe = yes`,
# so the profiles exist no matter who holds the device at startup. The cost:
# unprobed profiles get no ALSA mixer paths, so volume is software-only (the
# base station's own "Mic Capture Volume" stays at its 100% / 0 dB default).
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
        skip-probe = yes

        [Profile output:analog-stereo]
        description = Stereo Output only
        output-mappings = analog-stereo
        priority = 50
        skip-probe = yes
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

      # Inari (pkgs/inari) edits the base station's own settings over hidraw:
      # the hardware EQ and its presets, mic, sidetone, ANC. The device stores
      # them, so open it to change something and Quit from the tray (the close
      # button only hides it, and Quit also removes its virtual sinks). Its
      # udev rule gives the logged-in user access to SteelSeries hidraw nodes.
      # environment.systemPackages = [ pkgs.inari ];
      # services.udev.packages = [ pkgs.inari ];
    };
}
