{self, ...}: {
  flake.nixosModules.mediaServerConfiguration = {
    config,
    lib,
    pkgs-current,
    pkgs-unstable,
    ...
  }: {
    imports = [
      self.nixosModules.commonDefault
      self.nixosModules.commonSSH
      self.nixosModules.locationHome
      self.nixosModules.serviceNixLocalCache
      self.nixosModules.serviceNodeExporter
      self.nixosModules.serviceHealthChecks
      self.nixosModules.serviceAlloy
      self.nixosModules.serviceLoki
      self.nixosModules.serviceJellyfin
      self.nixosModules.serviceArr
      self.nixosModules.serviceSlskd
      self.nixosModules.serviceFlaresolverr
      self.nixosModules.serviceMuse
      self.nixosModules.serviceSamba
      self.nixosModules.serviceNFS
      self.nixosModules.serviceNextcloud
      self.nixosModules.serviceGitlab
      self.nixosModules.serviceGitlabRunner
      self.nixosModules.serviceN8N
      self.nixosModules.serviceSearxNG
      self.nixosModules.serviceFrigate
      ./_hardware-configuration.nix
      ./_packages.nix
    ];

    nixpkgs.pkgs = pkgs-current;

    hardware.graphics.enable = true;

    boot = {
      supportedFilesystems = ["zfs"];
      zfs.forceImportRoot = false;
      zfs.extraPools = ["pool0" "pool1"];
      binfmt.emulatedSystems = ["aarch64-linux"];
      loader.systemd-boot.enable = true;
      kernelParams = ["zfs.zfs_arc_max=3221225472"];
      kernel = {
        sysctl = {"vm.swappiness" = 10;};
      };
    };

    services.zfs.autoScrub.enable = true;
    # Both pools share one USB controller, which died when they were scrubbed together.
    systemd.services.zfs-scrub.script = lib.mkForce ''
      ${config.boot.zfs.package}/bin/zpool scrub -w pool0
      sleep 1h
      ${config.boot.zfs.package}/bin/zpool scrub -w pool1
    '';

    nix.settings.extra-platforms = ["aarch64-linux"];

    # ZFS requires a stable host ID for pool import.
    networking.hostId = "8b2e179e";
    networking.hostName = "media-server";

    # Keep the machine awake when used closed-lid as a server.
    services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
    systemd.sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
      AllowHybridSleep = "no";
      AllowSuspendThenHibernate = "no";
    };

    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 32768;
      }
    ];

    # Sum of the MemoryLow values of GitLab, its database and Nextcloud.
    systemd.slices.system.sliceConfig.MemoryLow = "2850M";

    # Pin postgresql version explicitly. By default it depends on system.stateVersion
    services.postgresql.package = pkgs-current.postgresql_17;

    # jobhunt's dashboard. It is deployed as a plain docker container and it is only temporary
    networking.firewall.extraCommands = ''
      iptables -A nixos-fw -p tcp --dport 8765 -s 10.0.0.0/16 -j nixos-fw-accept
    '';
    networking.firewall.extraStopCommands = ''
      iptables -D nixos-fw -p tcp --dport 8765 -s 10.0.0.0/16 -j nixos-fw-accept || true
    '';

    system.stateVersion = "24.11";
  };
}
