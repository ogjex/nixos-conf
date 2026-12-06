# `nix develop` gives you everything needed to manage secrets.
{
  perSystem =
    { pkgs, ... }:
    {
      devShells.default = pkgs.mkShell {
        packages = with pkgs; [
          sops
          age
          ssh-to-age
          mkpasswd
          nixos-rebuild
        ];
      };
      formatter = pkgs.nixfmt;
    };
}
