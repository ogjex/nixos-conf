# Container runtime (workstations and servers).
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.containers =
    { pkgs, ... }:
    {
      virtualisation.docker.enable = true;
      users.users.${user}.extraGroups = [ "docker" ];
      environment.systemPackages = with pkgs; [ distrobox ];
      virtualisation.docker.autoPrune = {
        enable = true;
        dates = "weekly";
      };
    };
}
