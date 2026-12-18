# The server edition has no GUI: a text menu at the first sign-in, and "heap-setup" after that.
{ config, pkgs, lib, ... }:
let
  setup = pkgs.writeShellApplication {
    name = "heap-setup";
    # sudo, heap-helper, tailscale, nmtui and timedatectl come from the system
    runtimeInputs = with pkgs; [ coreutils gnugrep gnused jq curl openssh iproute2 ];
    text = builtins.readFile ../scripts/firstboot-server.sh;
  };
in {
  config = lib.mkIf (!config.programs.hyprland.enable) {
    environment.systemPackages = [ setup ];
    # login shells only (not tmux panes), at a real terminal, for the machine's own user
    environment.loginShellInit = ''
      case $- in
        *i*)
          if [ -t 0 ] && [ -t 1 ] && [ -z "''${TMUX:-}" ] && [ "$(id -un)" = ${lib.escapeShellArg config.heap.user} ]; then
            ${setup}/bin/heap-setup --login
          fi ;;
      esac
    '';
  };
}
