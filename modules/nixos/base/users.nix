# Primary user. The *name* is eval-time (meta.nix); the password hash comes
# from sops (secrets/common.yaml -> users/<name>/hashedPassword).
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.base =
    { config, ... }:
    {
      sops.secrets."users/${user}/hashedPassword" = {
        sopsFile = config.my.secrets.common;
        neededForUsers = true; # decrypted before users are created
      };

      # Declarative users: passwords can only be changed via sops.
      # Make sure the secret exists *before* the first switch or you will be locked out.
      users.mutableUsers = false;

      users.users.${user} = {
        isNormalUser = true;
        extraGroups = [ "wheel" "networkmanager" ];
        hashedPasswordFile = config.sops.secrets."users/${user}/hashedPassword".path;
      };

      # root has no password; use sudo from the main user.
      users.users.root.hashedPassword = "!";
    };
}
