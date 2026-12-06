{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.dev-tools =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        chezmoi
        git-crypt
        gnupg
        gcc
        cmake
        gnumake
        fnm
        go
        sshpass
        libtelnet
      ];

      services.pcscd.enable = true; # smartcards / yubikey
      programs.gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
      };

      environment.variables.PATH = [ "/home/${user}/scripts" ];
    };
}
