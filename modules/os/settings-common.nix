# Workstation basics: locale, keyboard, and PipeWire audio.
{ self, ... }:
{
  flake.modules.nixos.settings-common = {
    imports = [ self.modules.nixos.locale ];

    services.xserver.xkb = {
      layout = "us";
      variant = "";
    };

    # Audio: PipeWire replacing PulseAudio, with rtkit for realtime scheduling.
    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };
  };
}
