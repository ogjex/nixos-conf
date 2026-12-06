# System gitconfig. The identity (name/e-mail) is rendered by sops into a file
# that git includes, so it never appears in the public repo or the Nix store.
{
  flake.modules.nixos.base =
    { config, ... }:
    {
      sops.secrets."git/name".sopsFile = config.my.secrets.common;
      sops.secrets."git/email".sopsFile = config.my.secrets.common;

      sops.templates."gitconfig-identity" = {
        mode = "0444"; # goal is keeping it out of git, not hiding it from local users
        content = ''
          [user]
            name = ${config.sops.placeholder."git/name"}
            email = ${config.sops.placeholder."git/email"}
        '';
      };

      programs.git = {
        enable = true;
        config = {
          init.defaultBranch = "main";
          include.path = config.sops.templates."gitconfig-identity".path;
          url."https://github.com/".insteadOf = [ "gh:" "github:" ];
        };
      };
    };
}
