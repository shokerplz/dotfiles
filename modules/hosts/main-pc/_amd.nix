{pkgs-current, ...}: {
  environment.sessionVariables.WLR_DRM_DEVICES = "/dev/dri/card1";

  services.xserver.videoDrivers = ["amdgpu"];

  hardware.amdgpu.opencl.enable = true;

  # RX 9070 XT tuning, applied at boot by LACT. The GUI can't change it while it is set here.
  # The limits that passed the tests on 2026-12-22 (VRAM checks, AI, 4K 3D with the CPU loaded; -60 mV also 90 min of Komari).
  # Lower voltage hangs the GPU in games (-120 mV about every 13 minutes). VRAM 1400 is slower, 1450 hangs.
  hardware.amdgpu.overdrive.enable = true;
  services.lact = {
    enable = true;
    settings = {
      # Has to be LACT's current one: it upgrades older configs in place and exits, as this file is read-only.
      version = 7;
      # LACT refuses a config without this section.
      daemon = {
        log_level = "info";
        admin_group = "wheel";
      };
      gpus."1002:7550-1043:061A-0000:03:00.0" = {
        voltage_offset = -60; # mV, stock 0
        max_memory_clock = 1375; # MHz, stock 1259
        power_cap = 350.0; # W, stock 317, max 374. Heavy 3D already runs the hotspot at ~95 C with fans at 100%, needs new thermal paste to go higher
      };
    };
  };

  programs.coolercontrol.enable = true;

  users.users.ikovalev.extraGroups = [
    "video"
    "render"
  ];

  environment.systemPackages = with pkgs-current; [
    rocmPackages.rocm-smi
    rocmPackages.rocminfo
  ];
}
