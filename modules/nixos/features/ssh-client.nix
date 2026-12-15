# Client-side SSH for workstations:
#  * private keys live in the password manager's SSH agent (1Password or Bitwarden);
#    only this machine's PUBLIC key comes from sops, linked to ~/.ssh/id_ed25519.pub.
#    The agent socket is meta.sshAgentSocket (modules/flake/meta.nix).
#    `IdentityFile <pub>` + `IdentitiesOnly` makes SSH ask the agent for exactly that
#    key, instead of offering every 1Password key ("Too many authentication failures").
#  * LAN address book (host -> IP) from secrets/workstations.yaml, included in ssh_config
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  agentSock = config.flake.meta.sshAgentSocket;
  lanHosts = [ "nix-desk-alpha" "nix-lap-x230-alpha" "nix-lap-hp-alpha" ];
in
{
  flake.modules.nixos.ssh-client =
    { config, lib, ... }:
    let
      ws = config.my.secrets.workstations;
      ph = config.sops.placeholder;
      sec = config.sops.secrets;
    in
    {
      sops.secrets = {
        # from the host's own file (defaultSopsFile)
        "ssh/id_ed25519_pub" = {
          owner = user;
          mode = "0444";
        };
      }
      // lib.genAttrs (map (h: "lan/${h}_ip") lanHosts) (_: { sopsFile = ws; });

      sops.templates."ssh_config-lan" = {
        mode = "0444";
        content = lib.concatMapStrings (h: ''
          Host ${h}
            HostName ${ph."lan/${h}_ip"}
        '') lanHosts;
      };

      programs.ssh.extraConfig = ''
        Include ${config.sops.templates."ssh_config-lan".path}

        Match localuser ${user}
          IdentityAgent ~/${agentSock}
          IdentityFile ${sec."ssh/id_ed25519_pub".path}
          IdentitiesOnly yes
      '';

      # ssh-add & friends talk to the same agent as ssh (main user only)
      environment.extraInit = ''
        if [ "$USER" = "${user}" ]; then export SSH_AUTH_SOCK="$HOME/${agentSock}"; fi
      '';

      systemd.tmpfiles.rules = [
        "d  /home/${user}/.ssh                0700 ${user} users -"
        "L+ /home/${user}/.ssh/id_ed25519.pub -    -       -     - ${sec."ssh/id_ed25519_pub".path}"
      ];
    };
}
