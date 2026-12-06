# Aspect "base" is spread over several files in this directory; flake-parts
# merges every definition of flake.modules.nixos.base into one module.
{ config, ... }:
let
  inherit (config.flake.meta) repo;
in
{
  flake.modules.nixos.base =
    { lib, ... }:
    {
      nix.settings = {
        experimental-features = [ "nix-command" "flakes" ];
        auto-optimise-store = true;
        trusted-users = [ "root" "@wheel" ];
      };

      nix.gc = {
        automatic = true;
        dates = lib.mkDefault "monthly";
        options = "--delete-older-than 30d";
      };
      nix.optimise = {
        automatic = true;
        dates = [ "monthly" ];
      };

      # The old config pointed at "./nixos#nix-desk", which is a relative path
      # and breaks under systemd. Pull from the repo instead; nixos-rebuild picks
      # the attribute matching the hostname.
      system.autoUpgrade = {
        enable = lib.mkDefault true;
        flake = lib.mkDefault repo;
        dates = lib.mkDefault "daily";
        allowReboot = lib.mkDefault false;
      };

      nixpkgs.config.allowUnfree = true;
      programs.nix-ld.enable = true;
    };
}
