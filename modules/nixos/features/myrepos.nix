# myrepos (mr). ~/.mrconfig comes from chezmoi (encrypted in the dotfiles repo).
#
# Cloning uses your own passphrase-protected keys from the password manager's SSH
# agent (meta.sshAgentSocket), so it can only happen while you are there. It starts
# when the agent's socket appears (manager running with its SSH agent on), not at
# boot or login: the manager asks you to approve, missing repos are cloned, existing
# ones are left alone. Once per login; run `mr checkout` yourself any time.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  agentSock = "%h/${config.flake.meta.sshAgentSocket}";
in
{
  flake.modules.nixos.myrepos =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.mr ];

      # Forgejo's host key, so batch-mode SSH never stops to ask.
      # Get it with: ssh-keyscan -p 222 -t ed25519 192.168.10.21
      # programs.ssh.knownHosts.forgejo = {
      #   hostNames = [ "[forgejo.lab.mrph.dk]:222" "[192.168.10.21]:222" ];
      #   publicKey = "ssh-ed25519 AAAA…";
      # };

      systemd.user.paths.mr-checkout = {
        description = "Clone repos once the password manager's SSH agent is up";
        wantedBy = [ "default.target" ];
        unitConfig.ConditionUser = user;
        pathConfig.PathExists = agentSock;
      };

      systemd.user.services.mr-checkout = {
        description = "Clone repositories listed in ~/.mrconfig";
        path = with pkgs; [ mr git openssh coreutils ];
        unitConfig = {
          ConditionUser = user;
          ConditionPathExists = "%h/.mrconfig";
        };
        environment = {
          SSH_AUTH_SOCK = agentSock;
          GIT_TERMINAL_PROMPT = "0";
          # BatchMode: never ask in a terminal (the manager still asks in its own window);
          # ConnectTimeout: an unreachable server fails in 10 s instead of ~2 min
          GIT_SSH_COMMAND = "ssh -o BatchMode=yes -o ConnectTimeout=10";
        };
        serviceConfig = {
          Type = "exec";            # rebuilds never wait for it
          RemainAfterExit = true;   # counts as done for this login; the path unit won't re-fire
        };
        script = ''
          cd "$HOME"
          mr --jobs 4 checkout || true   # a missing repo/server must not mark the session failed
        '';
      };
    };
}
