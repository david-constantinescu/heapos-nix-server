# As much hardware support as one image can carry, non-free firmware included
{ config, lib, pkgs, modulesPath, ... }:
let
  # Broadcom chips that only work well with the proprietary "wl" driver (PCI ids)
  needsWl = "4311|4312|4315|4327|4328|4329|432a|432b|432c|432d|4331|4353|4357|4358|4359|4360|4365|43a0|43b1|4727";
  # the wl driver itself is always on the system, so switching it on never needs a download
  useWl = config.heap.nonfree && !config.heap.broadcomStatic && pkgs.stdenv.hostPlatform.isx86; # wl only exists for PCs
  # the same ids as udev writes them: 0x4311|0x4312|...
  wlPattern = lib.concatMapStringsSep "|" (id: "0x${id}") (lib.splitString "|" needsWl);
in {
  imports = [ (modulesPath + "/profiles/all-hardware.nix") ./extra-drivers.nix ];

  nixpkgs.config.allowUnfree = true;
  # heap.nonfree is the switch in the installer and in Settings, Drivers. The ordinary
  # redistributable firmware stays either way: without it most Wi-Fi and graphics chips do nothing.
  hardware.enableAllFirmware = config.heap.nonfree;
  hardware.enableRedistributableFirmware = true;
  hardware.firmware = [ pkgs.sof-firmware ];
  hardware.cpu.intel.updateMicrocode = pkgs.stdenv.hostPlatform.isx86;
  hardware.cpu.amd.updateMicrocode = pkgs.stdenv.hostPlatform.isx86;

  # Some Wi-Fi drivers wedge (the Broadcom wl driver on 2012 MacBooks stops scanning and never comes back
  # until a restart). This checks every 20 seconds; if Wi-Fi has been down for about a minute while the
  # radio is meant to be on, it reconnects, and if that fails it reloads the driver and restarts NetworkManager.
  systemd.services.heap-wifi-watchdog = {
    description = "Bring Wi-Fi back when the driver wedges";
    after = [ "NetworkManager.service" ];
    path = [ pkgs.gawk pkgs.networkmanager pkgs.iproute2 pkgs.iputils pkgs.kmod pkgs.util-linux pkgs.coreutils pkgs.gnugrep pkgs.systemd ];
    serviceConfig = { Type = "oneshot"; StateDirectory = "heap-wifi"; };
    script = ''
      state=/var/lib/heap-wifi/fails
      nmcli radio wifi | grep -qx enabled || { echo 0 > $state; exit 0; }       # Wi-Fi switched off on purpose
      rfkill list wifi 2>/dev/null | grep -q "Soft blocked: yes" && { echo 0 > $state; exit 0; }
      dev=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2=="wifi"{print $1; exit}')
      [ -n "$dev" ] || exit 0
      # on a cable there is nothing to repair
      if ip route show default | grep -v " dev $dev " | grep -q default; then echo 0 > $state; exit 0; fi
      ok=1
      if nmcli -t -f DEVICE,STATE device | grep -q "^$dev:connected"; then
        gw=$(ip route show default dev "$dev" | awk '{print $3; exit}')
        if [ -n "$gw" ] && ! ping -c2 -W2 "$gw" >/dev/null 2>&1; then ok=0; fi
      else
        # no saved network, nothing to bring back
        nmcli -t -f TYPE connection show | grep -q wireless || { echo 0 > $state; exit 0; }
        ok=0
      fi
      if [ $ok = 1 ]; then echo 0 > $state; exit 0; fi
      n=$(( $(cat $state 2>/dev/null || echo 0) + 1 )); echo $n > $state
      echo "Wi-Fi down for check $n"
      if [ $n = 2 ]; then nmcli device connect "$dev" || true; fi
      if [ $n -ge 4 ]; then
        mod=$(basename "$(readlink -f /sys/class/net/$dev/device/driver/module 2>/dev/null)" 2>/dev/null || true)
        echo "Reloading the Wi-Fi driver ($mod) and restarting NetworkManager"
        systemctl stop NetworkManager
        [ -n "$mod" ] && { modprobe -r "$mod" || true; sleep 2; modprobe "$mod" || true; }
        systemctl start NetworkManager
        echo 0 > $state
      fi
    '';
  };
  systemd.timers.heap-wifi-watchdog = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnBootSec = "2min"; OnUnitInactiveSec = "20s"; };
  };

  # A MacBook that gets too hot is switched off by its own controller with no warning and no log. thermald slows
  # the processor down before that point, and a once-a-minute note of the hottest core is kept in the journal
  # ("journalctl -t heap-temp"), so the next time a computer vanishes the last temperature before it is known.
  services.thermald.enable = lib.mkDefault pkgs.stdenv.hostPlatform.isx86;
  systemd.services.heap-temp-log = {
    description = "Note the hottest processor core";
    serviceConfig.Type = "oneshot";
    path = [ pkgs.coreutils pkgs.util-linux ];
    script = ''
      max=0
      for f in /sys/class/hwmon/hwmon*/temp*_input; do
        [ -r "$f" ] || continue
        v=$(cat "$f" 2>/dev/null || echo 0)
        [ "$v" -gt "$max" ] 2>/dev/null && max=$v
      done
      [ "$max" -gt 0 ] && logger -t heap-temp "hottest sensor $((max / 1000)) C, load $(cut -d' ' -f1 /proc/loadavg)"
      exit 0
    '';
  };
  systemd.timers.heap-temp-log = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnBootSec = "1min"; OnUnitInactiveSec = "1min"; };
  };

  # wl is marked insecure (flaws reachable over Wi-Fi). It is shipped everywhere but only
  # loaded on machines that have one of the chips above; all others use kernel drivers.
  boot.extraModulePackages = lib.optional pkgs.stdenv.hostPlatform.isx86 config.boot.kernelPackages.broadcom_sta;
  boot.blacklistedKernelModules = lib.mkIf (!config.heap.broadcomStatic) [ "wl" ];
  nixpkgs.config.allowInsecurePredicate = pkg: lib.getName pkg == "broadcom-sta";
  # Reserve these chips for wl the moment they are found, so the kernel's own drivers (bcma, b43)
  # cannot take them first. Numbered 10 to run before the rule that loads drivers.
  services.udev.packages = lib.optional useWl (pkgs.writeTextDir "lib/udev/rules.d/10-heap-broadcom.rules" ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x14e4", ATTR{device}=="${wlPattern}", ATTR{driver_override}="wl", RUN+="${pkgs.kmod}/bin/modprobe wl"
  '');
  # and again before the network starts, in case another driver got there anyway
  systemd.services.broadcom-wl = {
    enable = useWl;
    description = "Use the Broadcom wl driver on chips that need it";
    wantedBy = [ "multi-user.target" ];
    before = [ "NetworkManager.service" ];
    path = [ pkgs.kmod pkgs.coreutils ];
    serviceConfig.Type = "oneshot";
    script = ''
      for dev in /sys/bus/pci/devices/*; do
        [ "$(cat "$dev/vendor")" = 0x14e4 ] || continue
        case "$(cat "$dev/device")" in ${wlPattern}) ;; *) continue ;; esac
        echo wl > "$dev/driver_override"
        if [ -e "$dev/driver" ] && [ "$(basename "$(readlink -f "$dev/driver")")" != wl ]; then
          echo "''${dev##*/}" > "$dev/driver/unbind"
        fi
        modprobe wl
        [ -e "$dev/driver" ] || echo "''${dev##*/}" > /sys/bus/pci/drivers_probe
      done
    '';
  };
  # wl cannot scan with a made-up hardware address, and stumbles over optional frame protection
  networking.networkmanager.settings = lib.mkIf useWl {
    "device-broadcom-wl" = { match-device = "driver:wl"; "wifi.scan-rand-mac-address" = "no"; };
    "connection-broadcom-wl" = { match-device = "driver:wl"; "wifi-sec.pmf" = 1; };
  };

  # Wi-Fi is switched on from the very first start, even if the firmware left it blocked. Only
  # that once: turning it off later is remembered as usual.
  systemd.services.heap-wifi-on = {
    description = "Switch Wi-Fi on at the first start";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-rfkill.service" ];
    before = [ "NetworkManager.service" ];
    unitConfig.ConditionPathExists = "!/var/lib/heap-wifi-on";
    path = [ pkgs.util-linux pkgs.coreutils ];
    serviceConfig.Type = "oneshot";
    script = "rfkill unblock wifi && touch /var/lib/heap-wifi-on";
  };

  # MacBooks: without this the fans barely react to heat
  services.mbpfan.enable = pkgs.stdenv.hostPlatform.isx86; # Intel Macs
  # the defaults let a MacBook reach 86 C before the fans run flat out; ask for full speed from the low 70s
  services.mbpfan.settings.general = { low_temp = lib.mkDefault 55; high_temp = lib.mkDefault 62; max_temp = lib.mkDefault 72; };
  systemd.services.mbpfan.unitConfig.ConditionPathExists = "/sys/devices/platform/applesmc.768";

  hardware.bluetooth.enable = true;
  hardware.usb-modeswitch.enable = true;   # USB 4G and Wi-Fi sticks
  hardware.sensor.iio.enable = true;       # rotation and light sensors
  services.hardware.bolt.enable = true;    # Thunderbolt
  services.fwupd.enable = true;            # firmware updates
  services.libinput.enable = true;

  # A phone on a USB cable is an internet connection, also while installing. Android works as
  # soon as USB tethering is on; an iPhone also has to be told to trust the computer.
  services.usbmuxd.enable = true;
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="05ac", ATTR{idProduct}=="12[9a]?", TAG+="systemd", ENV{SYSTEMD_WANTS}+="heap-iphone-pair.service"
    # keyboard backlight: users may set it
    ACTION=="add", SUBSYSTEM=="leds", KERNEL=="*kbd_backlight*", RUN+="${pkgs.coreutils}/bin/chgrp users /sys/class/leds/%k/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys/class/leds/%k/brightness"
  '';
  systemd.services.heap-iphone-pair = {
    description = "Ask a connected iPhone to trust this computer";
    after = [ "usbmuxd.service" ];
    path = [ pkgs.libimobiledevice ];
    serviceConfig.Type = "simple";
    # the question only appears on an unlocked phone, and the answer takes a moment
    script = ''
      for attempt in $(seq 40); do
        sleep 3
        idevicepair validate && exit 0
        idevicepair pair && exit 0
      done
    '';
  };

  environment.systemPackages = with pkgs; [ pciutils usbutils lm_sensors libimobiledevice ];
}
