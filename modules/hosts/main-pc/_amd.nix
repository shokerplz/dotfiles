{pkgs-current, ...}: {
  environment.sessionVariables.WLR_DRM_DEVICES = "/dev/dri/card1";

  services.xserver.videoDrivers = ["amdgpu"];

  hardware.amdgpu.opencl.enable = true;

  # RX 9070 XT tuning, applied at boot by LACT. The GUI can't change it while it is set here.
  # At the limits that passed short tests on 2026-12-21, no margin: -135 mV resets the GPU, VRAM 1400 is slower, 1450 hangs.
  hardware.amdgpu.overdrive.enable = true;
  services.lact = {
    enable = true;
    settings = {
      version = 5;
      # LACT refuses a config without this section.
      daemon = {
        log_level = "info";
        admin_group = "wheel";
      };
      gpus."1002:7550-1043:061A-0000:03:00.0" = {
        voltage_offset = -120; # mV, stock 0
        max_memory_clock = 1375; # MHz, stock 1259
        power_cap = 374.0; # W, stock 317
      };
    };
  };

  users.users.ikovalev.extraGroups = [
    "video"
    "render"
  ];

  environment.systemPackages = with pkgs-current; [
    rocmPackages.rocm-smi
    rocmPackages.rocminfo
  ];
}
