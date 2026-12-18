# Fleet management for the server edition: every server can report to a hub, one of them is the hub
# and serves the dashboard. The code is plain Python in ../fleet; the apps it installs are containers.
{ config, pkgs, lib, ... }:
let
  cfg = config.heap.fleet;
  pkgsFleet = import ../lib/fleet-pkgs.nix { inherit pkgs lib; };
  src = pkgsFleet.src;
  fleetCmd = pkgsFleet.fleet;
  appCmd = pkgsFleet.app;
  answersCmd = pkgsFleet.answers;
  isHub = cfg.role == "hub" || cfg.role == "hub+agent";
  isAgent = cfg.role == "agent" || cfg.role == "hub+agent";
  secrets = "/var/lib/heap-secrets";
in {
  environment.systemPackages = [ fleetCmd appCmd answersCmd ];
  environment.etc."heapos/fleet-catalog.json".source = "${src}/catalog.json";
  # app containers need to come back after a restart
  virtualisation.podman.enable = true;

  # apps asked for in the answers file are installed once, after the first start
  systemd.services.heap-apps-install = {
    description = "Install the apps chosen at install time";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/var/lib/heap-apps-wanted";
    path = [ appCmd pkgs.podman ];
    script = ''
      while IFS= read -r id; do [ -z "$id" ] || heap-app install "$id" || true; done < /var/lib/heap-apps-wanted
      rm -f /var/lib/heap-apps-wanted
    '';
    serviceConfig = { Type = "oneshot"; Restart = "on-failure"; RestartSec = 60; };
  };

  systemd.services.heap-apps = {
    description = "Start the apps installed from the HeapOS marketplace";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; ExecStart = "${appCmd}/bin/heap-app start-all"; };
  };

  # The hub joins its own fleet and the first start asks for nothing: the installer leaves the
  # dashboard password and a one-time token in /var/lib/heap-secrets (readable by root only).
  systemd.services.heap-fleet-hub = lib.mkIf isHub {
    description = "HeapOS fleet hub and dashboard";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    environment = {
      HEAP_FLEET_PASSWORD_FILE = "%d/hub-password";
      HEAP_FLEET_HUB_STATE = "/var/lib/heap-fleet-hub";
    } // lib.optionalAttrs (cfg.role == "hub+agent") { HEAP_FLEET_SELF_TOKEN_FILE = "/run/heap-fleet-hub/self-token"; };
    serviceConfig = {
      ExecStart = "${fleetCmd}/bin/heap-fleet hub --port ${toString cfg.hubPort}";
      DynamicUser = true;
      StateDirectory = "heap-fleet-hub";
      RuntimeDirectory = "heap-fleet-hub";
      LoadCredential = "hub-password:${secrets}/hub-password";
      Restart = "on-failure";
      RestartSec = 5;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };

  systemd.services.heap-fleet-agent = lib.mkIf isAgent {
    description = "HeapOS fleet agent";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "heap-fleet-enroll.service" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/var/lib/heap-fleet/agent.json";
    serviceConfig = { ExecStart = "${fleetCmd}/bin/heap-fleet agent"; Restart = "always"; RestartSec = 10; };
  };

  # joins the fleet once: with the token the installer left behind, or, on the hub itself, the one the
  # hub makes for its own server
  systemd.services.heap-fleet-enroll = lib.mkIf isAgent {
    description = "Join the HeapOS fleet";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ] ++ lib.optional isHub "heap-fleet-hub.service";
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "!/var/lib/heap-fleet/agent.json";
    path = [ fleetCmd pkgs.coreutils ];
    script = let
      own = cfg.role == "hub+agent";
      file = if own then "/run/heap-fleet-hub/self-token" else "${secrets}/enroll-token";
      hubArg = if own then "--hub http://127.0.0.1:${toString cfg.hubPort}" else lib.optionalString (cfg.hub != "") "--hub ${lib.escapeShellArg cfg.hub}";
    in ''
      for _ in $(seq 1 60); do [ -s ${file} ] && break; sleep 1; done
      [ -s ${file} ] || { echo "No enrolment token yet: ask the hub's dashboard for one (Add a server)."; exit 0; }
      token=$(head -n1 ${file})
      heap-fleet enroll ${hubArg} --token "$token"
      rm -f ${file}
    '';
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; Restart = "on-failure"; RestartSec = 30; };
  };

  # the dashboard and the discovery answer are reached from the local network
  networking.firewall.allowedTCPPorts = lib.mkIf isHub [ cfg.hubPort ];
  networking.firewall.allowedUDPPorts = lib.mkIf isHub [ 8471 ];
}
