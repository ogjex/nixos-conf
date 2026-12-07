# Bootstrap dotfiles with chezmoi on first login of the main user.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  repo = "https://github.com/ogjex/dotfiles.git";
in
{ 
  flake.modules.nixos.dotfiles =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.chezmoi ];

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
