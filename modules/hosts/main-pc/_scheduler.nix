{
  lib,
  pkgs-current,
  ...
}: {
  # Clocks go up sooner in light, bursty loads (slowest 1 % of simulated game frames 1.9 -> 1.4 ms).
  # Same idle power and same speed under full load (2026-12-23).
  powerManagement.cpuFreqGovernor = "performance";

  # scx_cake: ~5 % shorter frames in CPU-limited games and hardly any stutter with a compile running,
  # but 3-4 % slower at plain computing. So it only runs while a game is open.
  services.scx = {
    enable = true;
    scheduler = "scx_cake";
  };
  systemd.services.scx.wantedBy = lib.mkForce [];

  systemd.services.game-scheduler = {
    description = "Use the cake CPU scheduler while a game is open";
    wantedBy = ["multi-user.target"];
    path = [pkgs-current.procps];
    script = ''
      # wineserver: any Wine or Proton game. SteamLaunch: any game started by Steam.
      gaming() { pgrep -x wineserver >/dev/null || pgrep -f 'SteamLaunch AppId=' >/dev/null; }
      state=off
      while :; do
        if gaming; then now=on; else now=off; fi
        if [ "$now" != "$state" ]; then
          if [ "$now" = on ]; then systemctl start scx || true; else systemctl stop scx || true; fi
          state=$now
        fi
        sleep 5
      done
    '';
    postStop = "systemctl stop scx";
  };
}
