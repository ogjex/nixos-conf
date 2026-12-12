# Syncthing mesh: every workstation syncs the folders below with every other
# workstation and with the Debian backup VM. Device IDs are public (derived
# from each cert), so they live here; certs/keys stay in sops.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  home = "/home/${user}";

  devices = {
    nix-desk-alpha     = "J2JW6PP-SJE5YUJ-CLTXABA-6Y3CNDZ-WFHRWUL-BUFRM3I-TNGDKMU-SG3ODQL";
    nix-lap-x230-alpha = "AL36DVL-GDZN3AT-ZH7UWPX-KLY7HN4-JD53NSV-FXDATM4-UH3HBAC-G2KZWQC";
    nix-lap-hp-alpha   = "IZJ5G22-NC742JX-LHHM3MU-QHIAT3H-2EK3M6J-AZMLYXH-AZFNBUO-SECSQQG";
    backup-vm          = "6F3VQIM-N4C6VI3-TH5CCJV-ZZUTQQ4-R6V6SMX-3SCRX2Y-PZOP4B3-JTNF5A2";
  };

  # folder id = path; the id must match on every device, including the VM
  folders = {
    documents = { 
      id = "mpnej-u96pq";
      path = "${home}/Documents"; 
    };   # every machine, shared with everyone
    backgrounds = {
    path = "${home}/.config/backgrounds";
    };
    imgs = {
      id = "q2yk7-mv3il";
      path = "${home}/imgs";
      hosts = [ "nix-desk-alpha" ];
      shareWith = [ "backup-vm" ];
    };
    pictures = {
      path = "${home}/Pictures";
      hosts = [ "nix-desk-alpha" ];
      shareWith = [ "backup-vm" ];
    };
    zotero = {
      path = "${home}/Zotero";
      hosts = [ "nix-desk-alpha" "nix-lap-x230-alpha" ];
      shareWith = [ "backup-vm" "nix-desk-alpha" "nix-lap-x230-alpha" ];
    };
    # more desktop -> VM folders: copy the block above
  };
in
{
  flake.modules.nixos.syncthing =
    { config, lib, ... }:
    let
      self = config.networking.hostName;
      peers = lib.filterAttrs (n: _: n != self) devices;
      mine = lib.filterAttrs (_: f: lib.elem self (f.hosts or (lib.attrNames devices))) folders;
    in
    {
      assertions = lib.mapAttrsToList (n: f: {
        assertion = lib.all (d: devices ? ${d}) (f.shareWith or [ ] ++ f.hosts or [ ]);
        message = "syncthing folder '${n}': unknown device in hosts/shareWith";
      }) folders;

      sops.secrets."syncthing/cert".owner = user; # host file
      sops.secrets."syncthing/key".owner = user;
      sops.secrets."syncthing/guiPassword" = {
        sopsFile = config.my.secrets.workstations;
        owner = user;   # read by syncthing-init, which runs as you
      };

      systemd.tmpfiles.rules = [ "d ${home}/.config 0755 ${user} users -" ];
      systemd.services.syncthing.environment.STNODEFAULTFOLDER = "true";

      services.syncthing = {
        enable = true;
        inherit user;
        group = "users";
        configDir = "${home}/.config/syncthing";
        cert = config.sops.secrets."syncthing/cert".path;
        key = config.sops.secrets."syncthing/key".path;
        guiPasswordFile = config.sops.secrets."syncthing/guiPassword".path;
        openDefaultPorts = true;
        overrideDevices = true;
        overrideFolders = true;

        settings = {
          gui = {
            user = user;
            theme = "black";     # or "dark"
          };
          options.urAccepted = -1;
          devices = lib.mapAttrs (_: id: { inherit id; }) peers;
          folders = lib.mapAttrs (_: f: {
            inherit (f) path;
            devices = lib.remove self (f.shareWith or (lib.attrNames peers));
            versioning = {
              type = "trashcan";
              params.cleanoutDays = "30";
            };
          } // lib.optionalAttrs (f ? id) { inherit (f) id; }) mine;
        };
      };
    };
}
