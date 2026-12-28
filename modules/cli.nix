# the `heap` command, its privileged helper, and the packages recorded in packages.json
{ config, pkgs, lib, ... }:
let
  wanted = builtins.fromJSON (builtins.readFile ../packages.json);
  helper = pkgs.writeShellApplication {
    name = "heap-helper";
    runtimeInputs = [ pkgs.jq pkgs.git pkgs.util-linux pkgs.coreutils config.nix.package config.system.build.nixos-rebuild pkgs.flatpak pkgs.fwupd pkgs.openssh ];
    text = builtins.readFile ../scripts/helper.sh;
  };
  heap = pkgs.writeShellApplication {
    name = "heap";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ../scripts/heap.sh;
  };
  policy = pkgs.writeTextDir "share/polkit-1/actions/org.heapos.policy" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN" "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
    <policyconfig>
      <action id="org.heapos.helper">
        <message>HeapOS needs your password to change the system</message>
        <defaults><allow_any>auth_admin</allow_any><allow_inactive>auth_admin</allow_inactive><allow_active>auth_admin_keep</allow_active></defaults>
        <annotate key="org.freedesktop.policykit.exec.path">${helper}/bin/heap-helper</annotate>
      </action>
    </policyconfig>
  '';
  # Electron and Chromium don't recognise Hyprland, so they can't tell that GNOME's keyring is there
  # and say "an OS keyring couldn't be identified": name it for them
  app = name:
    let package = lib.getAttrFromPath (lib.splitString "." name) pkgs;
    in if builtins.elem name [ "vscode" "vscodium" "discord" "obsidian" "chromium" "brave" "google-chrome" ]
        && lib.functionArgs package.override ? commandLineArgs
      then package.override { commandLineArgs = "--password-store=gnome-libsecret"; }
      else package;
in {
  security.polkit.enable = true;
  # without this NixOS ships no setuid pkexec, and the store and settings can't ask for a password
  security.polkit.enablePkexecWrapper = true;
  environment.pathsToLink = [ "/share/polkit-1" ];
  environment.systemPackages = [ heap helper policy ]
    ++ map app wanted
    # Python libraries can only be imported when they belong to one interpreter
    ++ (let libraries = builtins.filter (lib.hasPrefix "python3Packages.") wanted;
        in lib.optional (libraries != [ ]) (lib.hiPrio (pkgs.python3.withPackages
          (ps: map (n: ps.${lib.removePrefix "python3Packages." n}) libraries))));
}
