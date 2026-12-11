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
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.mr ];

      systemd.user.services.mr-checkout = {
        description = "Clone repositories listed in ~/.mrconfig";
        wantedBy = [ "default.target" ];
        after = [ "chezmoi-bootstrap.service" ];
        path = with pkgs; [ mr git openssh coreutils ];
        unitConfig = {
          ConditionUser = user;
          ConditionPathExists = "%h/.mrconfig";
        };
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
          cd "$HOME"
          mr --jobs 4 checkout
        '';
      };
    };
}
