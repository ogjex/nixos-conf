# Dotfiles with chezmoi.
#  * First login on a new machine: clone the (public) dotfiles repo over HTTPS,
#    which needs no key and so can run unattended, then switch the remote to SSH.
#    Every later `chezmoi update` / push goes over SSH with your 1Password keys.
#  * chezmoi's age key (for encrypted dotfiles such as .mrconfig, .ssh/config) comes from sops.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  httpsRepo = "https://github.com/ogjex/dotfiles.git";
  sshRepo = "git@github.com:ogjex/dotfiles.git";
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

      # GitHub's host key, so the first SSH connection never stops to ask
      programs.ssh.knownHosts."github.com".publicKey =
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";

      systemd.user.services.chezmoi-bootstrap = {
        description = "Initial chezmoi apply";
        wantedBy = [ "default.target" ];
        path = with pkgs; [ chezmoi git openssh age ]; # age: chezmoi's built-in one can't do post-quantum
        unitConfig = {
          ConditionUser = user;
          ConditionPathExists = "!%h/.local/share/chezmoi";
        };
        environment = {
          GIT_TERMINAL_PROMPT = "0";         # never wait for a login
          GIT_HTTP_LOW_SPEED_LIMIT = "1000"; # give up on a stalled download...
          GIT_HTTP_LOW_SPEED_TIME = "30";    # ...after 30 s
        };
        serviceConfig = {
          Type = "exec";                     # rebuilds never wait for it
          Restart = "on-failure";            # e.g. no network yet
          RestartSec = 60;
        };
        script = ''
          chezmoi init --apply --force --promptDefaults ${httpsRepo}
          chezmoi git -- remote set-url origin ${sshRepo}
        '';
      };
    };
}
