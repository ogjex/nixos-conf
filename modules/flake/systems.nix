# Flake-level setup: supported systems and the `flake.modules.<class>.<name>`
# option that every feature/type/host file writes into.
{ inputs, ... }:
{
  imports = [ inputs.flake-parts.flakeModules.modules ];

  systems = [ "x86_64-linux" ];
}
