# PLACEHOLDER: replace with the output of `nixos-generate-config --show-hardware-config`
# on the laptop. Uses the same disk-label scheme as nix-desk so it evaluates as-is.
{
  flake.modules.nixos.host-nix-lap-x230-alpha-hardware =
    { config, lib, modulesPath, ... }:
    {
      imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

      boot.initrd.availableKernelModules = [ "xhci_pci" "ehci_pci" "ahci" "usb_storage" "sd_mod" "sdhci_pci" ];
      boot.initrd.kernelModules = [ "dm-snapshot" "cryptd" ];
      boot.kernelModules = [ ];
      boot.extraModulePackages = [ ];
      boot.initrd.luks.devices."cryptroot".device = "/dev/disk/by-label/NIXOS_LUKS";

      fileSystems."/" = {
        device = "/dev/disk/by-label/NIXOS_ROOT";
        fsType = "ext4";
      };
      fileSystems."/boot" = {
        device = "/dev/disk/by-label/NIXOS_BOOT";
        fsType = "vfat";
        options = [ "fmask=0077" "dmask=0077" ];
      };
      fileSystems."/home" =
        { device = "/dev/disk/by-label/NIXOS-HOME";
          fsType = "ext4";
        };

      swapDevices = [ { device = "/dev/disk/by-label/NIXOS_SWAP"; } ];

      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      hardware.enableAllFirmware = true;
      hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
    };
}
