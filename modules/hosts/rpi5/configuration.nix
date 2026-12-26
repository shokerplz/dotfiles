{self, ...}: {
  flake.nixosModules.rpi5Configuration = {
    pkgs-current,
    pkgs-old,
    ...
  }: {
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

    boot.kernelPackages = pkgs-old.linuxPackages_rpi4;
    # The kernel from 25.05 lacks the attributes these options take their defaults from.
    hardware.deviceTree.enable = true;
    system.boot.loader.kernelFile = "Image";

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
