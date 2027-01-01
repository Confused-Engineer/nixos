# What every workstation (desktop, laptop, g5-5587, surface) shares: the
# `david` account (users/david.nix) and his groups, weekly auto-upgrade (the
# auto-upgrade aspect's defaults), locale and keyboard, PipeWire audio,
# NetworkManager, printing, firmware updates and fonts.
{ self, ... }:
{
  flake.modules.nixos.workstation-base =
    { pkgs, ... }:
    {
      imports = with self.modules.nixos; [
        locale
        auto-upgrade
        david
      ];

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

      networking.networkmanager.enable = true;

      services.printing.enable = true;

      users.users.david.extraGroups = [
        "networkmanager"
        "audio"
        "openrazer"
        "dialout"
      ];

      services.fwupd.enable = true;

      environment.systemPackages = with pkgs; [
        git
        gparted
        sbctl
      ];

      fonts.packages = with pkgs; [
        nerd-fonts.jetbrains-mono
        nerd-fonts.symbols-only
        nerd-fonts.fira-code
        fira-sans
        fira-code
        font-awesome
        material-design-icons
        corefonts
      ];
    };
}
