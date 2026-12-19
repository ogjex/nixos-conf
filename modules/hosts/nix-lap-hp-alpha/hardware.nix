# Disks come from disko (disk-workstation). The rest of the hardware config is written
# by nixos-anywhere into _hardware-configuration.nix (the "_" keeps import-tree from
# loading it as a flake-parts module); it's imported here once it exists.
{
  flake.modules.nixos.host-nix-lap-hp-alpha-hardware =
    { lib, modulesPath, ... }:
    {
      imports =
        [ (modulesPath + "/installer/scan/not-detected.nix") ]
        ++ lib.optional (builtins.pathExists ./_hardware-configuration.nix) ./_hardware-configuration.nix;

      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      hardware.enableRedistributableFirmware = true;
    };
}
