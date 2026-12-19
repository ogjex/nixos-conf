# disko layouts for servers / k3s nodes: no encryption (they must boot unattended),
# no swap (kubelet expects it off).
#
#   small (default):        ESP 1G | root (rest of disk)
#   longhorn.enable:        ESP 1G | root 49G | LVM "longhorn" -> /var/lib/longhorn (rest)
#   + longhorn.extraDevice: second disk, whole -> LVM "longhorn2" -> /var/lib/longhorn-2
#
# Each Longhorn path is its own Longhorn disk (add /var/lib/longhorn-2 in the Longhorn UI
# or node spec), so a failed disk only takes its own replicas with it.
# LVM under them leaves room to grow a volume later (lvextend + resize2fs).
{ inputs, ... }:
{
  flake.modules.nixos.disk-server =
    { config, lib, ... }:
    let
      cfg = config.my.disk;
      ext4 = mountpoint: label: {
        type = "filesystem";
        format = "ext4";
        inherit mountpoint;
        extraArgs = [ "-L" label ];
      };
      longhornVg = mountpoint: label: {
        type = "lvm_vg";
        lvs.data = {
          size = "100%FREE";
          content = ext4 mountpoint label;
        };
      };
    in
    {
      imports = [ inputs.disko.nixosModules.disko ];

      options.my.disk = {
        device = lib.mkOption {
          type = lib.types.str;
          example = "/dev/sda";
        };
        longhorn = {
          enable = lib.mkEnableOption "an LVM volume for Longhorn after a 49G root";
          rootSize = lib.mkOption {
            type = lib.types.str;
            default = "49G";
          };
          extraDevice = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "/dev/sdb";
            description = "Optional second disk, used whole for Longhorn.";
          };
        };
      };

      config.disko.devices = lib.mkMerge [
        # main disk: ESP + root (+ Longhorn PV)
        {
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
                root = {
                  size = if cfg.longhorn.enable then cfg.longhorn.rootSize else "100%";
                  content = ext4 "/" "NIXOS_ROOT";
                };
              }
              // lib.optionalAttrs cfg.longhorn.enable {
                longhorn = {
                  size = "100%";
                  content = {
                    type = "lvm_pv";
                    vg = "longhorn";
                  };
                };
              };
            };
          };
        }

        (lib.mkIf cfg.longhorn.enable {
          lvm_vg.longhorn = longhornVg "/var/lib/longhorn" "LONGHORN";
        })

        # optional second disk, whole for Longhorn
        (lib.mkIf (cfg.longhorn.extraDevice != null) {
          disk.longhorn2 = {
            type = "disk";
            device = cfg.longhorn.extraDevice;
            content = {
              type = "gpt";
              partitions.longhorn = {
                size = "100%";
                content = {
                  type = "lvm_pv";
                  vg = "longhorn2";
                };
              };
            };
          };
          lvm_vg.longhorn2 = longhornVg "/var/lib/longhorn-2" "LONGHORN2";
        })
      ];
    };
}
