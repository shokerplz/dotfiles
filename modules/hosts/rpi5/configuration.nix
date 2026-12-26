{
  self,
  inputs,
  ...
}: {
  flake.nixosModules.rpi5Configuration = {pkgs-current, ...}: let
    pkgsCross = import inputs.nixpkgs-current {
      localSystem = "x86_64-linux";
      crossSystem = "aarch64-linux";
    };
  in {
    imports = [
      self.nixosModules.commonDefault
      self.nixosModules.commonSSH
      self.nixosModules.locationHome
      self.nixosModules.serviceGrafana
      self.nixosModules.servicePrometheus
      self.nixosModules.serviceMonitoring
      self.nixosModules.serviceAlloy
      self.nixosModules.serviceSpeedtestExporter
      self.nixosModules.serviceNodeExporter
      self.nixosModules.serviceCertExporter
      self.nixosModules.serviceCloudflareDDNS
      self.nixosModules.serviceReverseProxy
      ./_hardware-configuration.nix
      ./_docker.nix
      ./_packages.nix
      ./_network.nix
    ];

    nixpkgs.pkgs = pkgs-current;

    networking = {
      hostName = "rpi5";
      domain = "home";
    };

    boot.loader = {
      efi.canTouchEfiVariables = false;
      systemd-boot.enable = true;
    };

    # Raspberry Pi's own kernel: mainline cannot control the fan or read the CPU temperature.
    # rpiVersion 4 also covers the Pi 5, with 4K memory pages instead of 16K.
    # No cache has it, so cross-compile it: under emulation the build takes half a day.
    boot.kernelPackages = pkgsCross.linuxPackagesFor (
      pkgsCross.callPackage "${inputs.nixos-hardware}/raspberry-pi/common/kernel.nix" {rpiVersion = 4;}
    );

    # The UEFI firmware passes on the 2024 device tree from /boot. Kernels from 6.12 on find
    # no Ethernet in it, so systemd-boot has to load the one that belongs to the kernel.
    hardware.deviceTree = {
      name = "broadcom/bcm2712-rpi-5-b.dtb";
      filter = "bcm2712-rpi-5-b.dtb";
      # What the Pi firmware fills in at boot, but only in the device tree from /boot.
      overlays = [
        {
          name = "rpi5-firmware-values";
          dtsText = ''
            /dts-v1/;
            /plugin/;
            / { compatible = "raspberrypi,5-model-b"; };
            &fan { status = "okay"; };
            &rp1_pwm1 { status = "okay"; };
            &rp1_eth { local-mac-address = [2c cf 67 0e 9b 81]; };
            &dma40 { brcm,dma-channel-mask = <0x0f80>; };
          '';
        }
      ];
    };

    systemd.settings.Manager.RuntimeWatchdogSec = "15s";

    dotfiles.services.reverseProxy.enable = true;
    dotfiles.services.reverseProxy.sites = {
      builder.enable = true;
      files.enable = true;
      git.enable = true;
      homeAssistant.enable = true;
      jobs.enable = true;
      kino.enable = true;
      monitoring.enable = true;
      music.enable = true;
      n8n.enable = true;
      nixCache.enable = true;
      nvr.enable = true;
      searxng.enable = true;
    };

    system.stateVersion = "24.11";
  };
}
