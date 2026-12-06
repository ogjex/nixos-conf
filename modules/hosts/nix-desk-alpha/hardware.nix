# Was hardware-configuration.nix. Regenerate with `nixos-generate-config --show-hardware-config`
# and paste the body in here if the hardware changes.
{
  flake.modules.nixos.host-nix-desk-hardware =
    { config, lib, modulesPath, ... }:
    {
      imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

      boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usb_storage" "usbhid" "sd_mod" ];
      boot.initrd.kernelModules = [ "dm-snapshot" "cryptd" ];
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
      fileSystems."/home" = {
        device = "/dev/disk/by-label/NIXOS_HOME";
        fsType = "ext4";
      };
      swapDevices = [ { device = "/dev/disk/by-label/NIXOS_SWAP"; } ];

      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      hardware.enableAllFirmware = true;
      hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
    };
}
