# Num Lock is on while a password is being typed (login screen, lock screen, sudo and the permission window)
# and afterwards goes back to how it was before, also after a wrong password or a cancel.
{ config, lib, pkgs, ... }:
let
  numlock = pkgs.writeShellScriptBin "heap-numlock" ''
    export PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.ydotool pkgs.util-linux ]}
    ${builtins.readFile ../scripts/numlock.sh}
  '';

  # sudo and the permission window. The permission window's helper is sandboxed and its processes are killed
  # when it exits, so all it does is start and stop a service; the service does the work from outside.
  pam = pkgs.writeShellScript "heap-numlock-pam" ''
    export PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.systemd ]}
    asker=$PPID
    case "$PAM_TYPE" in
      auth)
        # someone signed in from another computer is not at this keyboard
        tr '\0' '\n' < /proc/$asker/environ 2>/dev/null | grep -q '^SSH_CONNECTION=' && exit 0
        systemctl start "heap-numlock@$asker.service" >/dev/null 2>&1 ;;
      # this step is only reached after the right password
      account) systemctl stop "heap-numlock@$asker.service" >/dev/null 2>&1 ;;
    esac
    exit 0
  '';

  hook = { order, type }: {
    inherit order;
    control = "optional";
    modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
    args = [ "quiet" "seteuid" "${pam}" ];
  };
  hooks = service: let rules = config.security.pam.services.${service}.rules; in {
    auth.heap-numlock = hook { order = rules.auth.unix.order - 10; type = "auth"; };
    account.heap-numlock = hook { order = rules.account.unix.order - 10; type = "account"; };
  };

  # the lock screen, with Num Lock around it; everything that locks runs "hyprlock"
  lock = pkgs.writeShellScriptBin "hyprlock" ''
    ${numlock}/bin/heap-numlock start $$
    ${pkgs.hyprlock}/bin/hyprlock "$@"
    status=$?
    ${numlock}/bin/heap-numlock end $$
    exit $status
  '';
in
{
  environment.systemPackages = [ numlock ];
  programs.hyprlock.package = lock;
  users.users.greeter.extraGroups = [ "ydotool" ];
  # who is holding Num Lock on, shared by everyone who may press keys through ydotool
  systemd.tmpfiles.rules = [ "d /run/heap-numlock 2770 root ydotool -" ];

  # holds Num Lock on until the asker is gone (cancelled, or gave up) or says the password was right.
  # The short wait at the end lets the next try take over, so the light does not blink between tries.
  systemd.services."heap-numlock@" = {
    description = "Num Lock on while process %i asks for a password";
    unitConfig.CollectMode = "inactive-or-failed";
    serviceConfig = {
      Type = "simple";
      ExecStartPre = "${numlock}/bin/heap-numlock start %i";
      ExecStart = "${pkgs.bash}/bin/sh -c 'while [ -d /proc/%i ]; do ${pkgs.coreutils}/bin/sleep 0.3; done; ${pkgs.coreutils}/bin/sleep 1.5'";
      ExecStopPost = "${numlock}/bin/heap-numlock end %i";
    };
  };

  security.pam.services.sudo.rules = hooks "sudo";
  security.pam.services.polkit-1.rules = hooks "polkit-1";
}
