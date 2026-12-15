# Eval-time facts shared by all modules.
#
# NOTE: sops-nix decrypts at *activation* time, so anything NixOS needs while
# *evaluating* (the login name in users.users.<name>, hostnames, option keys)
# cannot come from sops. Keep only non-sensitive identifiers here; personal data
# (full name, e-mail, IPs, keys, passwords) lives in ./secrets and is consumed
# through sops-nix at runtime. If you want even the username out of the public
# repo, move this file into a private flake input (see README).
{ lib, ... }:
{
  options.flake.meta = lib.mkOption {
    type = with lib.types; lazyAttrsOf anything;
    default = { };
  };

  config.flake.meta = {
    owner.username = "jex";
    repo = "github:ogjex/nixos-conf";
    timeZone = "Europe/Copenhagen";
    # SSH agent of the password manager, relative to $HOME. The only line to change
    # when switching managers:
    #   1Password: ".1password/agent.sock"
    #   Bitwarden / Vaultwarden (desktop app, not Flatpak): ".bitwarden-ssh-agent.sock"
    #sshAgentSocket = ".bitwarden-ssh-agent.sock";
    sshAgentSocket = ".1password/agent.sock";
  };
}
