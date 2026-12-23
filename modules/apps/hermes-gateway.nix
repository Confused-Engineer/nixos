# Hermes gateway as a declarative systemd user service (home-manager side).
#
# Why not `hermes gateway install`: the unit it writes to
# ~/.config/systemd/user pins absolute /nix/store paths of whatever Hermes
# build was current that day. Nothing regenerates it on a rebuild, so once
# `nix.gc` collects that build the unit fails with 203/EXEC in a restart
# loop, and Hermes Desktop then refuses it (service_identity_unverified).
# Here the unit is rebuilt with every generation and always points at the
# same build as the `hermes` CLI and Hermes Desktop
# (programs.hermes-agent.package), which the generation keeps alive.
#
# Why not upstream's `services.hermes-agent.gateway.enable`: enabling
# services.hermes-agent puts Hermes in managed mode (HERMES_MANAGED + a
# ~/.hermes/.managed marker), which makes `hermes config set`, `hermes setup`
# and the Desktop settings pages refuse to write config.yaml.
#
# The unit name is deliberately NOT hermes-gateway.service: Hermes treats
# that name as its own and, on every gateway start, rewrites it to its
# generated text (which would fail on this read-only store symlink). Under
# any other name Hermes sees a custom supervisor (`--external-supervisor`,
# INVOCATION_ID) and leaves respawning to systemd. Hermes Desktop finds the
# running gateway and attaches to it instead of spawning its own.
#
# The [Service] settings mirror Hermes's generated unit
# (hermes_cli/gateway_systemd_unit_text.py): exit 75 = "restart me",
# 78 = fatal config error (don't loop), ExecStop marks the stop as planned,
# ExecStopPost reaps helpers left in the cgroup.
#
# Without linger it runs only while the user is logged in. Hosts that want it
# from boot (cron jobs, Bot Mode routines) set users.users.<name>.linger on
# the NixOS side; desktop does, laptop deliberately does not.
{
  flake.modules.homeManager.hermes-gateway =
    { config, pkgs, ... }:
    let
      hermes = config.programs.hermes-agent.package;
      python = "${hermes.hermesVenv}/bin/python3";
      home = config.home.homeDirectory;
    in
    {
      systemd.user.services.hermes-agent-gateway = {
        Unit = {
          Description = "Hermes Agent Gateway (declarative)";
          StartLimitIntervalSec = 0;
        };
        Service = {
          Type = "simple";
          ExecStart = "${hermes}/bin/hermes gateway run --quiet --external-supervisor";
          WorkingDirectory = "${home}/.hermes";
          Environment = [
            "HERMES_HOME=${home}/.hermes"
            "HERMES_SUPERVISED_CHILD=1"
            # Profile paths, not store paths, so tools the agent runs follow
            # the current generation too.
            "PATH=/run/wrappers/bin:${home}/.nix-profile/bin:/etc/profiles/per-user/${config.home.username}/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin"
          ];
          Restart = "always";
          # Respawn fast: after `hermes gateway restart` (SIGUSR1, exit 75) Hermes
          # waits 15 s for the supervisor, and a slow respawn lets Hermes Desktop
          # spawn its own detached gateway in the gap. Back off to 30 s so the
          # "another gateway already serves this profile" exit-75 loop stays cheap.
          RestartSec = 1;
          RestartSteps = 5;
          RestartMaxDelaySec = 30;
          RestartForceExitStatus = 75;
          SuccessExitStatus = 75;
          RestartPreventExitStatus = 78;
          KillMode = "mixed";
          KillSignal = "SIGTERM";
          ExecReload = "${pkgs.coreutils}/bin/kill -USR1 $MAINPID";
          ExecStop = "-${python} -m gateway.systemd_stop_mark";
          ExecStopPost = "-${python} -m gateway.cgroup_cleanup";
          TimeoutStopSec = 70;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
