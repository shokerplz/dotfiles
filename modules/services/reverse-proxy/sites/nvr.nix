{...}: {
  flake.nixosModules.reverseProxySiteNvr = {
    config,
    lib,
    ...
  }: let
    cfg = config.dotfiles.services.reverseProxy;
    siteCfg = cfg.sites.nvr;
  in {
    options.dotfiles.services.reverseProxy.sites.nvr.enable = lib.mkEnableOption "Frigate NVR reverse proxy site";

    config = lib.mkIf (cfg.enable && siteCfg.enable) {
      services.nginx.virtualHosts."nvr.ikovalev.nl" = {
        enableACME = true;
        forceSSL = true;
        acmeRoot = null;
        listenAddresses = ["10.0.1.20"];
        extraConfig = ''
          access_log /var/log/nginx/nvr.ikovalev.nl-access.log;
          error_log /var/log/nginx/nvr.ikovalev.nl-error.log error;
          allow 10.0.0.0/16;
          deny all;
          # Face library uploads; the same limit as Frigate's own nginx.
          client_max_body_size 20M;
        '';
        locations."/" = {
          # Frigate's port that requires a login.
          proxyPass = "http://media-server.home:8971";
          proxyWebsockets = true;
          extraConfig = ''
            # Frigate gives its API 360 s, and video must not be spooled to this host's disk.
            proxy_read_timeout 360s;
            proxy_buffering off;
          '';
        };
      };
    };
  };
}
