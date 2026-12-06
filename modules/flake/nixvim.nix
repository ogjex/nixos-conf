# Standalone nixvim package + check (was in the old flake.nix),
# and a NixOS aspect that imports the nixvim module.
{ inputs, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    let
      nvim = inputs.nixvim.legacyPackages.${system}.makeNixvimWithModule {
        inherit pkgs;
        module = { };
      };
    in
    {
      packages.default = nvim;
      checks.nixvim = inputs.nixvim.lib.${system}.check.mkTestDerivationFromNvim {
        inherit nvim;
        name = "A nixvim configuration";
      };
    };

  flake.modules.nixos.nixvim = {
    imports = [ inputs.nixvim.nixosModules.nixvim ];
  };
}
