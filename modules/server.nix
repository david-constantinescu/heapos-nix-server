{ config, lib, ... }: {
  imports = [ ./server-welcome.nix ./fleet.nix ];
  # Servers are reached over SSH: with keys only once some are configured, else with the password.
  # Desktops listen only when keys are configured.
  services.openssh = {
    enable = !config.programs.hyprland.enable || config.heap.ssh || config.heap.sshKeys != [ ];
    settings.PasswordAuthentication = config.heap.sshKeys == [ ] || config.heap.sshPassword;
    settings.PermitRootLogin = "no";
  };
  services.tailscale.enable = true;
  services.fstrim.enable = true;
  # machines that serve things must never fall asleep; ordinary desktops and laptops may
  systemd.sleep.settings.Sleep = lib.mkIf config.heap.neverSleep { AllowSuspend = "no"; AllowHibernation = "no"; AllowHybridSleep = "no"; AllowSuspendThenHibernate = "no"; };
  services.logind.settings.Login = lib.mkIf config.heap.neverSleep { HandleLidSwitch = "ignore"; HandleLidSwitchExternalPower = "ignore"; };
}
