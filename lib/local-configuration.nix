# This computer's own settings, like /etc/nixos/configuration.nix on plain NixOS.
# (/etc/nixos/configuration.nix points here.) Updates never touch this file.
#
# Edit it with:   sudo nano /etc/heap/local/configuration.nix
# Then apply:     heap rebuild          (and  heap rollback  undoes it)
#
# What you set here wins over what the installer chose. A setting written here also wins over the same
# switch in Settings, so leave a line commented out if you want to keep changing it there.
{ config, lib, pkgs, ... }:
{
  # networking.hostName = "my-computer";
  # heap.timeZone = "Europe/Bucharest";
  # heap.locale = "en_US.UTF-8";
  # heap.region = "ro_RO.UTF-8";          # dates, numbers, paper and units
  # heap.keyboard = "us";
  # heap.autoLogin = true;
  # heap.neverSleep = true;              # never suspend, ignore the lid
  # heap.keepBuilds = 100;               # keep this many system builds (0: delete by age)
  # heap.autoUpdate = false;
  # heap.extras = true;                  # video player, PDF viewer, clock, camera and so on
  # heap.nonfree = true;                 # drivers and firmware that are not free software
  # heap.nvidia = true;
  # heap.ssh = true;
  # heap.sshKeys = [ "ssh-ed25519 AAAA... me" ];

  # environment.systemPackages = with pkgs; [ htop vlc ];
  # networking.firewall.allowedTCPPorts = [ 8080 ];
  # services.tailscale.enable = true;
}
