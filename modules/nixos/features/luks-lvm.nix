# Disk layout from the LVM-on-LUKS install guide, shared by all workstations:
# LUKS partition labelled NIXOS_LUKS, opened as "cryptroot", LVM inside.
{
  flake.modules.nixos.luks-lvm = {
    boot.initrd.kernelModules = [ "dm-snapshot" "cryptd" ];
    boot.initrd.luks.devices."cryptroot" = {
      device = "/dev/disk/by-label/NIXOS_LUKS";
      allowDiscards = true;      # let fstrim reach the SSD through LUKS
      bypassWorkqueues = true;   # lower latency on SSDs
    };
  };
}
