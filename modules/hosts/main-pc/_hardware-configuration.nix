{
  config,
  modulesPath,
  lib,
  pkgs,
  ...
}: {
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "vmd"
    "xhci_pci"
    "ahci"
    "nvme"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];

  # RAID0 of the two SanDisk SATA SSDs (A03AA072, A03A892C), mounted at /data/stripe.
  # PROGRAM only silences the NixOS mdmonitor warning: mdmonitor never starts for RAID0.
  boot.swraid = {
    enable = true;
    mdadmConf = ''
      ARRAY /dev/md/stripe metadata=1.2 UUID=3c27b85d:d7a4abcc:489aca8b:3d83e710
      PROGRAM ${pkgs.util-linux}/bin/logger
    '';
  };

  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/a3456bbb-4264-40ae-b790-4acc4bc815cc";
      fsType = "xfs";
    };

    "/data" = {
      device = "/dev/disk/by-uuid/2dd7bc19-1598-401c-902a-0cb26f2cfee8";
      fsType = "xfs";
    };

    # nofail: a dead stripe member shouldn't block boot.
    "/data/stripe" = {
      device = "/dev/disk/by-uuid/fba0eb76-bc9e-4b86-9dd1-ccc57dc25921";
      fsType = "xfs";
      options = ["nofail"];
    };

    "/boot" = {
      device = "/dev/disk/by-uuid/DEA5-E73F";
      fsType = "vfat";
      options = [
        "fmask=0022"
        "dmask=0022"
      ];
    };
  };

  # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
  # (the default) this is the recommended approach. When using systemd-networkd it's
  # still possible to use this option, but it's recommended to use it in conjunction
  # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
  networking.useDHCP = lib.mkDefault true;
  # networking.interfaces.enp5s0.useDHCP = lib.mkDefault true;
  # networking.interfaces.wlo1.useDHCP = lib.mkDefault true;

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
