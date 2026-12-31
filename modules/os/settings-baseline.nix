# Workstation baseline: the `david` user, weekly auto-upgrade (the
# auto-upgrade aspect's defaults), networking, printing, firmware updates,
# fonts.
{ self, ... }:
{
  flake.modules.nixos.settings-baseline =
    { pkgs, ... }:
    {
      imports = [ self.modules.nixos.auto-upgrade ];

      networking.networkmanager.enable = true;

      services.printing.enable = true;

      users.users.david = {
        isNormalUser = true;
        description = "david";
        # Provisioning password — should be changed on first login. Set via
        # `passwd` after install. (Not `password` because that's permanent.)
        initialPassword = "vmtest";
        extraGroups = [
          "networkmanager"
          "wheel"
          "audio"
          "openrazer"
          "dialout"
        ];
      };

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
