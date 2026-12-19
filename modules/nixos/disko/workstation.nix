# disko layout for laptops and desktops: one disk, LUKS2 + LVM, same labels and names
# as the hand-installed machines (NIXOS_*, cryptroot, lvmroot).
#
#   ESP 1G (/boot) | LUKS "cryptroot" -> LVM "lvmroot": swap | root | home (rest)
#
# Sizes per host:  >= 512 GB disk: rootSize "100G", swapSize "64G" (defaults)
#                  <  512 GB disk: rootSize "80G",  swapSize = installed RAM (e.g. "16G")
# swap >= RAM keeps hibernation working.
#
# At install time nixos-anywhere hands disko the LUKS passphrase in /tmp/disk.key
# (--disk-encryption-keys); afterwards the passphrase is typed at boot as usual.
{ inputs, ... }:
{
  flake.modules.nixos.disk-workstation =
    { config, lib, ... }:
    let
      cfg = config.my.disk;
    in
    {
      imports = [ inputs.disko.nixosModules.disko ];

      options.my.disk = {
        device = lib.mkOption {
          type = lib.types.str;
          example = "/dev/nvme0n1";
          description = "Whole disk to (re)partition. Check with lsblk in the installer.";
        };
        rootSize = lib.mkOption {
          type = lib.types.str;
          default = "100G";
        };
        swapSize = lib.mkOption {
          type = lib.types.str;
          default = "64G";
        };
      };

      config = {
        disko.devices = {
          disk.main = {
            type = "disk";
            inherit (cfg) device;
            content = {
              type = "gpt";
              partitions = {
                ESP = {
                  size = "1G";
                  type = "EF00";
                  content = {
                    type = "filesystem";
                    format = "vfat";
                    mountpoint = "/boot";
                    mountOptions = [ "umask=0077" ];
                    extraArgs = [ "-n" "NIXOS_BOOT" ];
                  };
                };
                luks = {
                  size = "100%";
                  content = {
                    type = "luks";
                    name = "cryptroot";
                    passwordFile = "/tmp/disk.key"; # only used while formatting
                    extraFormatArgs = [ "--label" "NIXOS_LUKS" ];
                    settings = {
                      allowDiscards = true;
                      bypassWorkqueues = true;
                    };
                    content = {
                      type = "lvm_pv";
                      vg = "lvmroot";
                    };
                  };
                };
              };
            };
          };

          lvm_vg.lvmroot = {
            type = "lvm_vg";
            lvs = {
              swap = {
                size = cfg.swapSize;
                content = {
                  type = "swap";
                  resumeDevice = true; # hibernation
                  extraArgs = [ "-L" "NIXOS_SWAP" ];
                };
              };
              root = {
                size = cfg.rootSize;
                content = {
                  type = "filesystem";
                  format = "ext4";
                  mountpoint = "/";
                  extraArgs = [ "-L" "NIXOS_ROOT" ];
                };
              };
              home = {
                size = "100%FREE"; # disko creates 100% volumes last
                content = {
                  type = "filesystem";
                  format = "ext4";
                  mountpoint = "/home";
                  extraArgs = [ "-L" "NIXOS_HOME" ];
                };
              };
            };
          };
        };

        boot.initrd.kernelModules = [ "dm-snapshot" "cryptd" ];
        base.hibernation.device = lib.mkDefault "/dev/disk/by-label/NIXOS_SWAP";
      };
    };
}
