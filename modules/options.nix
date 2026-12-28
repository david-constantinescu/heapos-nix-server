# Per-machine settings. The installer writes local/machine.json and local/hardware.nix; local/configuration.nix
# is the file to edit by hand, and what it says wins.
{ config, lib, ... }:
let
  file = ../local/machine.json;
  m = if builtins.pathExists file then builtins.fromJSON (builtins.readFile file) else { };
  hw = ../local/hardware.nix;
  extra = ../local/extra.nix;   # your own NixOS settings for this computer; updates never touch it
  own = ../local/configuration.nix;
  str = default: description: lib.mkOption { type = lib.types.str; inherit default description; };
  bool = default: description: lib.mkOption { type = lib.types.bool; inherit default description; };
in {
  imports = lib.optional (builtins.pathExists hw) hw ++ lib.optional (builtins.pathExists extra) extra
    ++ lib.optional (builtins.pathExists own) own;

  options.heap = {
    user = str (m.user or "user") "The main user";
    fullName = str (m.fullName or "") "Their display name";
    # no real device as a default: formatting must always name one
    disk = str (m.disk or "/dev/disk/by-id/HEAP-NO-DISK-CHOSEN") "Disk the installer erases";
    diskMode = str "whole" "whole: the drive is HeapOS's alone; free or partition: shared with other systems";
    encrypt = bool (m.encrypt or false) "Encrypt the disk with LUKS";
    timeZone = str (m.timeZone or "Europe/Bucharest") "";
    locale = str (m.locale or "en_US.UTF-8") "";
    region = str (m.region or "en_US.UTF-8") "Formats for dates, times, numbers, paper and units";
    keyboard = str (m.keyboard or "us") "XKB layout";
    autoLogin = bool false "Start the desktop without a login screen";
    neverSleep = bool false "Never suspend, ignore the lid";
    keepBuilds = lib.mkOption { type = lib.types.ints.unsigned; default = 0; description = "Keep this many system builds (0: delete by age)"; };
    extras = bool (m.extras or false) "Everyday apps: video player, PDF viewer, clock, camera and so on (modules/extras.json)";
    autoUpdate = bool (m.autoUpdate or true) "Upgrade automatically";
    nvidia = bool (m.nvidia or false) "NVIDIA's proprietary driver";
    nonfree = bool (m.nonfree or true) "Use drivers and firmware that are not free software";
    drivers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = m.drivers or [ ];
      description = "Extra drivers, by their names in apps/settings/drivers.json";
    };
    broadcomStatic = bool false "This machine always uses the Broadcom wl driver";
    accent = str (m.accent or "#0A84FF") "Default accent colour";
    ssh = bool (m.ssh or false) "Run an SSH server so this computer can be reached from another one";
    sshPassword = bool (m.sshPassword or ((m.sshKeys or [ ]) == [ ])) "Let the password log in over SSH as well as keys";
    fleet = {
      role = lib.mkOption { type = lib.types.enum [ "none" "agent" "hub" "hub+agent" ]; default = (m.fleet or { }).role or "none"; description = "Part in a fleet of servers: reports to a hub, or is the hub"; };
      hub = str ((m.fleet or { }).hub or "") "Address of the hub that this server reports to";
      hubPort = lib.mkOption { type = lib.types.port; default = (m.fleet or { }).hubPort or 8470; description = "Port of the dashboard, when this server is the hub"; };
    };
    sshKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = m.sshKeys or [ ];
      description = "Public keys that may log in over SSH; with none, desktops run no SSH server";
    };
  };

  config = {
    # what was chosen for this computer wins over a preset machine's lib.mkDefault
    networking.hostName = lib.mkIf (m ? hostName) (lib.mkOverride 900 m.hostName);
    heap.autoLogin = lib.mkIf (m ? autoLogin) (lib.mkOverride 900 m.autoLogin);
    # where someone coming from NixOS looks first (left alone when a file is already there)
    # the flake link is what makes a plain `sudo nixos-rebuild switch` build HeapOS (an existing file is left alone)
    systemd.tmpfiles.rules = [ "L /etc/nixos/configuration.nix - - - - /etc/heap/local/configuration.nix"
                               "L /etc/nixos/flake.nix - - - - /etc/heap/flake.nix" ];
    environment.etc."xdg/heap/theme.json".text = builtins.toJSON { accent = config.heap.accent; mode = "dark"; wallpaper = null; };
    environment.etc."heap-keyboard".text = config.heap.keyboard;
  };
}
