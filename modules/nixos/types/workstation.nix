# Shared by laptops and desktops: everything a machine you sit in front of needs.
{ config, ... }:
{
  flake.modules.nixos.workstation = {
    # The disk layout is chosen per host, not here:
    #   luks-lvm         machines installed by hand (LVM-on-LUKS guide, disk labels)
    #   disk-workstation machines installed with disko / nixos-anywhere
    imports = with config.flake.modules.nixos; [
      base
      dotfiles
      dark-mode
      desktop-mango
      plymouth
      audio
      fonts
      gui-apps
      notifications
      dev-tools
      containers
      k8s-tools
      ssh-client
      syncthing
      idle
      myrepos
      tailscale
#      nixvim
    ];
  };
}
