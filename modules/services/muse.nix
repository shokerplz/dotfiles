{...}: {
  flake.nixosModules.serviceMuse = {pkgs, ...}: let
    museDir = "/mnt/zfs-pool0/music/muse";
    backupDir = "${museDir}/backups/nightly";
  in {
    systemd.tmpfiles.rules = [
      "d ${museDir} 0755 root root -"
      "d ${backupDir} 0700 root root -"
    ];

    # muse.db sits on the NVMe (no redundancy); keep the last 7 nightly copies on pool0.
    systemd.services.muse-db-backup = {
      description = "Back up muse.db to pool0";
      serviceConfig.Type = "oneshot";
      path = [pkgs.sqlite pkgs.findutils];
      script = ''
        name=muse-$(date +%F).db
        rm -f ${backupDir}/.$name.tmp
        sqlite3 /var/lib/muse/muse.db "VACUUM INTO '${backupDir}/.$name.tmp'"
        mv ${backupDir}/.$name.tmp ${backupDir}/$name
        ls -1t ${backupDir}/muse-*.db | tail -n +8 | xargs -r rm --
      '';
    };

    systemd.timers.muse-db-backup = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "04:00";
        Persistent = true;
      };
    };

    networking.firewall.extraCommands = ''
      iptables -A nixos-fw -p tcp --dport 4535 -s 10.0.0.0/16 -j nixos-fw-accept
    '';

    networking.firewall.extraStopCommands = ''
      iptables -D nixos-fw -p tcp --dport 4535 -s 10.0.0.0/16 -j nixos-fw-accept || true
    '';
  };
}
