# Bootstrap dotfiles with chezmoi on first login of the main user.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  repo = "https://github.com/ogjex/dotfiles.git";
in
{ 
  flake.modules.nixos.dotfiles =
    { config, pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.chezmoi ];

      sops.secrets."chezmoi/ageKey" = {
        sopsFile = config.my.secrets.workstations;
        owner = user;
        mode = "0400";
      };

      systemd.tmpfiles.rules = [
        "d  /home/${user}/.config/chezmoi         0700 ${user} users -"
        "L+ /home/${user}/.config/chezmoi/key.txt -    -       -     - ${config.sops.secrets."chezmoi/ageKey".path}"
      ];

      systemd.user.services.chezmoi-bootstrap = {
        description = "Initial chezmoi apply";
        wantedBy = [ "default.target" ];
        path = with pkgs; [ chezmoi git openssh ];
        unitConfig = {
          ConditionUser = user;
          ConditionPathExists = "!%h/.local/share/chezmoi";
        };
        serviceConfig = {
          Type = "oneshot";
          Restart = "on-failure";
          RestartSec = 30;
        };
        script = "chezmoi init --apply --force --promptDefaults ${repo}";
      };
    }; 
}          
