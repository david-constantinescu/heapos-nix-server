# Automatic upgrades, on both editions. The logic is in apps/welcome/autoupdate.py.
# Follow along with: journalctl -u heap-update
{ config, pkgs, lib, ... }:
let
  gui = config.programs.hyprland.enable;
in {
  # /etc/heap is read by root (rebuilds) and by the user (heap search), so git and
  # nix must accept it whoever owns it.
  programs.git = { enable = true; config.safe.directory = "/etc/heap"; };

  # On a desktop, building packages gives way to whatever is being done: an update
  # on a two-core laptop must not make the browser and the pointer stutter.
  nix.daemonCPUSchedPolicy = lib.mkIf gui (lib.mkDefault "idle");
  nix.daemonIOSchedClass = lib.mkIf gui (lib.mkDefault "idle");

  systemd.services.heap-update = {
    description = "Install HeapOS updates";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    # the update rebuilds the system that defines this unit: never stop or restart it mid-switch
    restartIfChanged = false;
    stopIfChanged = false;
    unitConfig.X-StopOnRemoval = false;
    environment = config.nix.envVars // config.networking.proxy.envVars // {
      HOME = "/root";
      PYTHONUNBUFFERED = "1";
      SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    } // lib.optionalAttrs gui {
      HEAP_NOTIFY_USER = config.heap.user;
      HEAP_NOTIFY_SEND = "${pkgs.libnotify}/bin/notify-send";
    };
    # heap-helper only updates Flatpak apps when it can see flatpak
    path = [ config.nix.package pkgs.gitMinimal pkgs.util-linux pkgs.flatpak config.systemd.package ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${../apps/welcome/autoupdate.py}";
      StateDirectory = "heap-update";
      Nice = 19;
      IOSchedulingPriority = 7;
      # most of an update's work before the builds is in this service itself
      CPUWeight = 20;
      IOWeight = 20;
    };
  };

  # Hourly so that a laptop that was off, offline or unplugged catches up soon;
  # updates themselves happen at most once a day.
  systemd.timers.heap-update = lib.mkIf config.heap.autoUpdate {
    description = "Check for HeapOS updates";
    wantedBy = [ "timers.target" ];
    timerConfig = { OnCalendar = "hourly"; RandomizedDelaySec = "20min"; Persistent = true; };
  };
}
