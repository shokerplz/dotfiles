{ ... }:
{
  flake.nixosModules.serviceSlskd =
    { config, pkgs, ... }:
    let
      musicBaseDir = "/mnt/zfs-pool0/music";
      musicDataDir = "${musicBaseDir}/data";
      slskdDir = "${musicBaseDir}/slskd";
      slskdDownloadsDir = "${slskdDir}/downloads";
      slskdIncompleteDir = "${slskdDir}/incomplete";
      listenPort = 50300;
    in
    {
      imports = [
        ../../secrets/music.nix
      ];

      services.slskd = {
        enable = true;

        environmentFile = config.sops.templates.slskd_env.path;

        settings = {
          web.port = 5030;
          soulseek.listen_port = listenPort;
          shares.directories = [ musicDataDir ];
          directories = {
            downloads = slskdDownloadsDir;
            incomplete = slskdIncompleteDir;
          };
        };
      };

      sops.templates.slskd_env.restartUnits = [ "slskd.service" ];

      systemd.services.slskd.serviceConfig.UMask = "0002";

      # .NET >= 8.0.33 keeps named-mutex state in <passwd home>/.dotnet (not
      # $HOME, not /tmp). The default /var/empty is unwritable, so slskd exits 0
      # at startup ("singleton mutex") and Restart=on-failure never fires.
      users.users.slskd.home = "/var/lib/slskd";

      # listen_port sits inside net.ipv4.ip_local_port_range, so without this an
      # ephemeral outbound socket can steal it before slskd binds.
      boot.kernel.sysctl."net.ipv4.ip_local_reserved_ports" = toString listenPort;

      # slskd 0.24.5 can hang while disconnecting from Soulseek. It never reconnects
      # from there and its /health still says "Healthy", so look at the connection
      # (https://github.com/jpdillingham/Soulseek.NET/issues/937). Plain
      # "Disconnected" is left alone: slskd retries that itself, and after a login
      # from another client a restart would only kick that client out.
      systemd.services.slskd-watchdog = {
        description = "Restart slskd when its Soulseek connection hangs";
        path = [
          pkgs.curl
          pkgs.jq
        ];
        serviceConfig = {
          Type = "oneshot";
          LoadCredential = "api-key:${config.sops.secrets.slskd_api_key.path}";
        };
        script = ''
          # Prints the state only while the connection is between two states.
          changing_state() {
            curl --silent --show-error --fail --max-time 10 \
              --header @<(printf 'X-API-Key: %s' "$(cat "$CREDENTIALS_DIRECTORY/api-key")") \
              http://127.0.0.1:${toString config.services.slskd.settings.web.port}/api/v0/server \
              | jq --raw-output 'select(.isTransitioning) | .state'
          }

          systemctl --quiet is-active slskd.service || exit 0
          stuck=$(changing_state)
          if [ -z "$stuck" ]; then exit 0; fi
          for _ in {1..8}; do
            sleep 15
            if [ "$(changing_state)" != "$stuck" ]; then exit 0; fi
          done
          echo "Soulseek connection has been '$stuck' for two minutes, restarting slskd"
          systemctl restart slskd.service
        '';
      };

      systemd.timers.slskd-watchdog = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5m";
          OnUnitInactiveSec = "5m";
        };
      };

      systemd.tmpfiles.rules = [
        "d ${musicDataDir} 2775 root arr -"
        "d ${slskdDir} 2775 slskd arr -"
        "d ${slskdDownloadsDir} 2775 slskd arr -"
        "d ${slskdIncompleteDir} 2775 slskd arr -"
      ];

      networking.firewall.extraCommands = ''
        iptables -A nixos-fw -p tcp --dport 5030 -s 10.0.0.0/16 -j nixos-fw-accept
        iptables -A nixos-fw -p tcp --dport ${toString listenPort} -j nixos-fw-accept
      '';

      networking.firewall.extraStopCommands = ''
        iptables -D nixos-fw -p tcp --dport 5030 -s 10.0.0.0/16 -j nixos-fw-accept || true
        iptables -D nixos-fw -p tcp --dport ${toString listenPort} -j nixos-fw-accept || true
      '';
    };
}
