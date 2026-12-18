# As much hardware support as one image can carry, non-free firmware included
{ config, lib, pkgs, modulesPath, ... }:
let
  # Broadcom chips that only work well with the proprietary "wl" driver (PCI ids)
  needsWl = "4311|4312|4315|4327|4328|4329|432a|432b|432c|432d|4331|4353|4357|4358|4359|4360|4365|43a0|43b1|4727";
  # the wl driver itself is always on the system, so switching it on never needs a download
  useWl = config.heap.nonfree && !config.heap.broadcomStatic;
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
  hardware.cpu.intel.updateMicrocode = true;
  hardware.cpu.amd.updateMicrocode = true;

  # wl is marked insecure (flaws reachable over Wi-Fi). It is shipped everywhere but only
  # loaded on machines that have one of the chips above; all others use kernel drivers.
  boot.extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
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
  services.mbpfan.enable = true;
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
