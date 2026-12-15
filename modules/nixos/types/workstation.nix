# Shared by laptops and desktops: everything a machine you sit in front of needs.
{ config, ... }:
{
  flake.modules.nixos.workstation = {
    imports = with config.flake.modules.nixos; [
      luks-lvm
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
#      nixvim
    ];
  };
}
