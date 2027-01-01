# david: the NixOS account, and his home-manager config in two layers.
#
#   nixos.david             the account itself (workstation-base and hermes
#                           import it and add their own groups/keys)
#   homeManager.david-base  what every home-manager host gets (the `hermes`
#                           CLI); wired in by the home-manager aspect
#   homeManager.david-workstation / nixos.david-workstation
#                           the workstation home on top: managed bash,
#                           MangoHud, Hermes Desktop and the desktop apps.
#                           Workstations import nixos.david-workstation.
#
# Host-specific additions live with the host, e.g.
# modules/hosts/desktop/home.nix.
{ inputs, self, ... }:
{
  flake.modules.nixos.david = {
    users.users.david = {
      isNormalUser = true;
      description = "david";
      # Provisioning password — change it with `passwd` after install.
      # (Not `password`: that's permanent.)
      initialPassword = "vmtest";
      extraGroups = [ "wheel" ];
    };
  };

  flake.modules.homeManager.david-base =
    { lib, ... }:
    {
      imports = [ inputs.hermes-agent.homeManagerModules.default ];

      # Hermes agent: the `hermes` CLI. State lives in ~/.hermes; run
      # `hermes setup` once per host to pick a provider. The gateway
      # service is added per host (hermes-gateway.nix on desktop/laptop,
      # upstream's services.hermes-agent on the `hermes` VM).
      programs.hermes-agent.enable = true;

      home.username = "david";
      home.homeDirectory = "/home/david";
      home.stateVersion = lib.mkDefault "25.11";
    };

  flake.modules.homeManager.david-workstation =
    { pkgs, ... }:
    {
      imports = with self.modules.homeManager; [
        bash
        mangohud
      ];

      custom.bash = {
        fancy = true;
        nixosAlias = true;
        startHyprland = false;
      };

      # Hermes Desktop app (launcher entry) next to the CLI from david-base.
      programs.hermes-agent.desktop.enable = true;

      home.packages = with pkgs; [
        ungoogled-chromium
        baobab
        discord
        gimp
        onlyoffice-desktopeditors
        # moonlight-qt # temp disable until ffmpeg fix
        nixfmt
        nixfmt-tree
        obsidian
        pavucontrol
        prismlauncher
        vlc
        vscode
        nixd
        zsh
        zsh-completions
        qFlipper
        apps2samsung
        feishin
        tigervnc
      ];
    };

  flake.modules.nixos.david-workstation = {
    home-manager.users.david.imports = [ self.modules.homeManager.david-workstation ];
  };
}
