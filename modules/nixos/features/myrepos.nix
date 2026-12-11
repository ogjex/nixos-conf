# myrepos (mr) with a confidential ~/.mrconfig from sops (workstations.yaml -> mrconfig).
# The secret is copied (not symlinked) into ~, because mr resolves repo paths
# relative to the config file's real location. On every login, missing repos
# are cloned; existing ones are left alone.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.myrepos =
    { config, pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.mr ];

      sops.secrets.mrconfig = {
        sopsFile = config.my.secrets.workstations;
        owner = user;
        mode = "0400";
      };

      systemd.user.services.mr-checkout = {
        description = "Clone repositories listed in ~/.mrconfig";
        wantedBy = [ "default.target" ];
        path = with pkgs; [ mr git openssh coreutils ];
        unitConfig.ConditionUser = user;
        environment = {
          GIT_TERMINAL_PROMPT = "0";                   # never hang on a password prompt
          GIT_SSH_COMMAND = "ssh -o BatchMode=yes";
        };
        serviceConfig = {
          Type = "oneshot";
          Restart = "on-failure";                      # e.g. network not up yet
          RestartSec = 60;
        };
        script = ''
          install -m 600 ${config.sops.secrets.mrconfig.path} "$HOME/.mrconfig"
          cd "$HOME"
          mr --jobs 4 checkout
        '';
      };
    };
}
