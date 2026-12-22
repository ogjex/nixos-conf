{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.dev-tools =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        betterleaks
        git-crypt
        pre-commit
        gnupg
        gcc
        cmake
        gnumake
        fnm
        go
        sshpass
        ruff
        pyright
        yamllint
        ansible-lint
        opentofu
        tflint
        shellcheck
        shfmt
        libtelnet
      ];

      services.pcscd.enable = true; # smartcards / yubikey
      programs.gnupg.agent = {
        enable = true;
        enableSSHSupport = false; # SSH goes to the password manager's agent (meta.sshAgentSocket)
      };

      # ~/scripts on PATH for the main user only. Putting a user-writable dir on
      # everyone's PATH (root included) would let anything running as jex
      # plant commands that root later executes.
      environment.extraInit = ''
        if [ "$USER" = "${user}" ]; then PATH="$HOME/scripts:$PATH"; fi
      '';
    };
}
