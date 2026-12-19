# Blocks advertising, tracking and malware names for the whole computer (scripts/heap-adblock). On by default;
# Settings > Ad Blocker turns it off and manages it.
{ pkgs, ... }:
let
  adblock = pkgs.writeScriptBin "heap-adblock" (builtins.replaceStrings [ "#!/usr/bin/env python3" ]
    [ "#!${pkgs.python3}/bin/python3" ] (builtins.readFile ../scripts/heap-adblock));
in {
  environment.systemPackages = [ adblock ];
  networking.networkmanager.dns = "dnsmasq";
  systemd.services.heap-adblock = {
    description = "Refresh the ad blocker's list";
    after = [ "NetworkManager.service" "network-online.target" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.networkmanager ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${adblock}/bin/heap-adblock update --if-stale";
      Nice = 19;
      Restart = "on-failure";
      RestartSec = 120;
    };
  };
  # soon after start-up, then twice a day (it downloads only when the list is a day old)
  systemd.timers.heap-adblock = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnBootSec = "45s"; OnUnitActiveSec = "6h"; };
  };
}
