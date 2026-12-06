# Turns `configurations.nixos.<host>.module` into `flake.nixosConfigurations.<host>`.
# Hosts never call nixosSystem themselves; they only declare which aspects they import.
{ lib, config, inputs, ... }:
{
  options.configurations.nixos = lib.mkOption {
    description = "NixOS hosts. Each entry becomes flake.nixosConfigurations.<name>.";
    default = { };
    type = lib.types.lazyAttrsOf (
      lib.types.submodule {
        options.module = lib.mkOption {
          type = lib.types.deferredModule;
          description = "Top-level NixOS module for this host.";
        };
      }
    );
  };

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: { module }:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        module
        { networking.hostName = lib.mkDefault name; }
      ];
    }
  ) config.configurations.nixos;
}
