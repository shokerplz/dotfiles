{config, ...}: let
  frigateSecretFile = ./frigate.yaml;
in {
  sops.secrets.frigate_camera_user = {
    sopsFile = frigateSecretFile;
    key = "camera_user";
  };

  sops.secrets.frigate_camera_password = {
    sopsFile = frigateSecretFile;
    key = "camera_password";
  };

  sops.secrets.frigate_mqtt_password = {
    sopsFile = frigateSecretFile;
    key = "mqtt_frigate_password";
  };

  sops.templates.frigate_env = {
    content = ''
      FRIGATE_MQTT_PASSWORD="${config.sops.placeholder.frigate_mqtt_password}"
    '';
    restartUnits = ["frigate.service"];
  };

  sops.templates.go2rtc_env = {
    content = ''
      CAMERA_USER="${config.sops.placeholder.frigate_camera_user}"
      CAMERA_PASSWORD="${config.sops.placeholder.frigate_camera_password}"
    '';
    restartUnits = ["go2rtc.service"];
  };
}
