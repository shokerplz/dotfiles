{inputs, ...}: {
  flake.nixosModules.serviceFrigate = {
    config,
    lib,
    pkgs-unstable,
    ...
  }: let
    # Camera video lives on pool1; the database and config stay on the NVMe.
    mediaPaths = map (dir: "/var/lib/frigate/${dir}") ["recordings" "clips" "exports"];

    # Each zone is the ground inside the fence, so only someone on the property raises an
    # alert and passers-by behind the fence do not. Points are x,y fractions of the frame.
    # A zone cannot be named after a camera; both front cameras see the same yard.
    cameras = {
      garden = {
        ip = "10.0.1.232";
        zones.back_garden = "0,0.497,0.24,0.4,0.375,0.347,0.54,0.285,0.688,0.249,0.715,0.079,0.757,0.1,0.731,0.334,0.992,0.509,0.974,0.592,0.885,1,0.1,1,0.01,0.585";
      };
      front_left = {
        ip = "10.0.1.234";
        zones.front_yard = "0.074,0.412,0.368,0.208,0.717,0.538,0.838,0.397,0.969,0.521,0.788,1,0.25,1";
      };
      front_right = {
        ip = "10.0.1.235";
        zones.front_yard = "0.054,0.572,0.22,0.43,0.619,0.169,0.796,0.338,0.899,0.469,0.904,0.537,0.695,1,0.166,1";
      };
    };

    # Dahua RTSP subtypes on these IPC-HDW5442TM-ASE: 0 is 2688x1520 H.265 + AAC,
    # 2 is 1280x720 H.264 + G.711A. Subtype 1 (704x576) is not 16:9, so it is unused.
    # go2rtc expands ''${VAR} from its environment, so credentials stay out of the store.
    # The cameras advertise a talk-back channel although they have no speaker. Frigate's
    # live view asks go2rtc for it, go2rtc then reconnects to the camera, and the gap
    # makes Frigate restart detection; backchannel=0 keeps go2rtc from offering it.
    cameraStream = ip: subtype: "rtsp://\${CAMERA_USER}:\${CAMERA_PASSWORD}@${ip}:554/cam/realmonitor?channel=1&subtype=${toString subtype}#backchannel=0";
    restream = name: "rtsp://127.0.0.1:8554/${name}";

    detectionModel = pkgs-unstable.frigate.models.openvino.ssdlite_mobilenet_v2_coco;

    # nixpkgs builds the web UI for the site root, but Home Assistant's add-on serves it
    # under its own path. Keep upstream's /BASE_PATH/ placeholder; nginx rewrites it below.
    frigatePackage = pkgs-unstable.frigate.overrideAttrs (old: {
      passthru =
        old.passthru
        // {
          web = old.passthru.web.overrideAttrs (web: {
            postPatch = let
              stripBasePath = ''
                substituteInPlace package.json \
                  --replace-fail "--base=/BASE_PATH/" ""
              '';
            in
              assert lib.hasInfix stripBasePath web.postPatch;
                lib.replaceStrings [stripBasePath] [""] web.postPatch;
          });
        };
    });
  in {
    # Frigate 0.18 needs the module and nginx modules it was packaged with, so
    # use the nixpkgs-unstable module and evaluate it against unstable packages.
    disabledModules = ["services/video/frigate.nix"];
    imports = [
      ../../secrets/frigate.nix
      (args: import "${inputs.nixpkgs-unstable}/nixos/modules/services/video/frigate.nix" (args // {pkgs = pkgs-unstable;}))
    ];

    services.frigate = {
      enable = true;
      package = frigatePackage;
      hostname = "nvr.ikovalev.nl";
      vaapiDriver = "radeonsi";
      # The build-time config check runs without secrets; any value fills the placeholder.
      preCheckConfig = "export FRIGATE_MQTT_PASSWORD=check";
      settings = {
        ffmpeg.hwaccel_args = "preset-vaapi";

        # Home Assistant gets events and switches over MQTT; the broker is its Mosquitto
        # add-on. Frigate replaces the placeholder with the variable from its environment file.
        mqtt = {
          enabled = true;
          host = "10.0.1.211";
          user = "frigate";
          password = "{FRIGATE_MQTT_PASSWORD}";
        };

        detectors.cpu = {
          type = "openvino";
          device = "CPU";
        };
        model = {
          width = 300;
          height = 300;
          input_tensor = "nhwc";
          input_pixel_format = "bgr";
          path = "${detectionModel.model}";
          labelmap_path = "${detectionModel.labelmap}";
        };

        detect = {
          enabled = true;
          width = 1280;
          height = 720;
          fps = 5;
        };
        objects.track = ["person" "car" "bicycle" "motorcycle" "cat" "dog"];
        snapshots.enabled = true;
        # Sound events (bark, fire alarm, speech, yell) from the camera microphones.
        audio.enabled = true;
        semantic_search.enabled = true;
        face_recognition.enabled = true;

        # Three 4 Mbit/s main streams write about 125 GiB a day, so 85 days fill 10.4 TiB
        # (11.4 TB) of the 12 TiB quota. Frigate drops the oldest hours if space runs short.
        record = {
          enabled = true;
          continuous.days = 85;
          # How long alerts and detections stay listed; their video is inside the 85 days.
          alerts.retain.days = 85;
          detections.retain.days = 85;
        };

        # The web UI offers go2rtc live view (stream picker, sound) only for names listed
        # here. Frigate never starts or configures go2rtc itself, so only the names matter.
        go2rtc.streams = lib.mapAttrs (name: _: restream name) config.services.go2rtc.settings.streams;

        # go2rtc holds the only connection to each camera; Frigate reads its restream.
        cameras =
          lib.mapAttrs (name: camera: {
            zones = lib.mapAttrs (_: coordinates: {inherit coordinates;}) camera.zones;
            # A person or car outside the zones is still logged, as a detection.
            review.alerts.required_zones = lib.attrNames camera.zones;
            ffmpeg.inputs = [
              {
                path = restream name;
                input_args = "preset-rtsp-restream";
                roles = ["record"];
              }
              {
                path = restream "${name}_sub";
                input_args = "preset-rtsp-restream";
                roles = ["detect" "audio"];
              }
            ];
            # The first entry (by name) is the default: H.264 plays in every browser,
            # the H.265 main stream only where the browser can decode it.
            live.streams = {
              "720p" = "${name}_sub";
              "Full 2K" = name;
            };
            # The cameras' clock overlay changes every second and would count as motion.
            motion.mask.timestamp = {
              friendly_name = "Timestamp overlay";
              coordinates = "0.5,0,1,0,1,0.12,0.5,0.12";
            };
          })
          cameras;
      };
    };

    services.go2rtc = {
      enable = true;
      package = pkgs-unstable.go2rtc;
      settings = {
        # The API can run arbitrary sources; only Frigate's nginx may reach it.
        api.listen = "127.0.0.1:1984";
        webrtc.candidates = ["media-server.home:8555"];
        streams =
          lib.concatMapAttrs (name: camera: {
            ${name} = cameraStream camera.ip 0;
            "${name}_sub" = [
              (cameraStream camera.ip 2)
              # Browsers need AAC for audio over MSE; only runs while someone listens.
              "ffmpeg:${name}_sub#audio=aac"
            ];
          })
          cameras;
      };
    };

    systemd.services.go2rtc.serviceConfig.EnvironmentFile = config.sops.templates.go2rtc_env.path;

    services.nginx = {
      # Built with the unstable nginx modules the Frigate module asks for.
      package = lib.mkForce pkgs-unstable.nginxMainline;
      # Any port other than 5000 makes Frigate require a login.
      virtualHosts.${config.services.frigate.hostname} = {
        listen = [
          {
            addr = "0.0.0.0";
            port = 8971;
          }
        ];
        # Port 5000 skips the login and grants admin. Home Assistant's Frigate Proxy add-on
        # uses it, so the sidebar panel needs only the HA login; the firewall admits only HA.
        # The LAN address, not 0.0.0.0, keeps containers on docker0 (Nextcloud) out.
        extraConfig = ''
          listen 10.0.1.21:5000;

          # Upstream's rewrite of the /BASE_PATH/ placeholder (see frigatePackage). The add-on
          # sends its path as X-Ingress-Path; without that header the paths become /.
          sub_filter 'href="/BASE_PATH/' 'href="$http_x_ingress_path/';
          sub_filter 'url(/BASE_PATH/' 'url($http_x_ingress_path/';
          sub_filter '"/BASE_PATH/dist/' '"$http_x_ingress_path/dist/';
          sub_filter '"/BASE_PATH/js/' '"$http_x_ingress_path/js/';
          sub_filter '"/BASE_PATH/assets/' '"$http_x_ingress_path/assets/';
          sub_filter '"/BASE_PATH/locales/' '"$http_x_ingress_path/locales/';
          sub_filter '"/BASE_PATH/monacoeditorwork/' '"$http_x_ingress_path/assets/';
          sub_filter 'return"/BASE_PATH/"' 'return window.baseUrl';
          sub_filter '<body>' '<body><script>window.baseUrl="$http_x_ingress_path/";</script>';
          # NixOS serves .js as text/javascript; upstream's image uses application/javascript.
          sub_filter_types text/css text/javascript application/javascript;
          sub_filter_once off;
        '';
      };
    };

    # nginx binds the DHCP address above, so it must wait until the network is up.
    systemd.services.nginx = {
      wants = ["network-online.target"];
      after = ["network-online.target"];
    };

    fileSystems =
      lib.genAttrs mediaPaths (path: {
        device = "pool1/frigate/${baseNameOf path}";
        fsType = "zfs";
        # pool1's USB enclosure has failed to enumerate at boot; do not block boot on it.
        options = ["nofail"];
      })
      // {
        # Segments are written here before they move to pool1; keep that churn off the NVMe.
        "/var/cache/frigate" = {
          device = "tmpfs";
          fsType = "tmpfs";
          options = ["size=1G"];
        };
      };

    # Without pool1 Frigate would record onto the NVMe, so refuse to start instead.
    systemd.services.frigate.unitConfig.RequiresMountsFor = mediaPaths;
    # Downloaded models would fill the tmpfs cache and vanish on reboot; keep them on disk.
    systemd.services.frigate.serviceConfig = {
      EnvironmentFile = [config.sops.templates.frigate_env.path];
      StateDirectory = lib.mkForce ["frigate" "frigate/model_cache"];
      BindPaths = ["/var/lib/frigate/model_cache:/var/cache/frigate/model_cache"];
    };
    systemd.tmpfiles.rules = map (path: "d ${path} 0750 frigate frigate -") mediaPaths;

    networking.firewall.extraCommands = ''
      iptables -A nixos-fw -p tcp --dport 8971 -s 10.0.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp --dport 8555 -s 10.0.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --dport 8555 -s 10.0.0.0/16 -j nixos-fw-accept
      # Home Assistant only: go2rtc's RTSP and Frigate's port 5000 have no login.
      iptables -A nixos-fw -p tcp --dport 8554 -s 10.0.1.211 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp --dport 5000 -s 10.0.1.211 -j nixos-fw-accept
    '';

    networking.firewall.extraStopCommands = ''
      iptables -D nixos-fw -p tcp --dport 8971 -s 10.0.0.0/16 -j nixos-fw-accept || true
      iptables -D nixos-fw -p tcp --dport 8555 -s 10.0.0.0/16 -j nixos-fw-accept || true
      iptables -D nixos-fw -p udp --dport 8555 -s 10.0.0.0/16 -j nixos-fw-accept || true
      iptables -D nixos-fw -p tcp --dport 8554 -s 10.0.1.211 -j nixos-fw-accept || true
      iptables -D nixos-fw -p tcp --dport 5000 -s 10.0.1.211 -j nixos-fw-accept || true
    '';
  };
}
