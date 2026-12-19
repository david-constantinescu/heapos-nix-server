{ config, pkgs, lib, ... }: {
  imports = [ ./options.nix ./cli.nix ./drivers.nix ./disk.nix ./updates.nix ./region.nix ./speed.nix ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # heap.keepBuilds = N keeps the newest N system builds instead of deleting by age
  nix.gc = { automatic = true; dates = "weekly"; options = if config.heap.keepBuilds > 0 then "" else "--delete-older-than 30d"; };
  systemd.services.nix-gc.preStart = lib.mkIf (config.heap.keepBuilds > 0)
    "${config.nix.package}/bin/nix-env --delete-generations +${toString config.heap.keepBuilds} -p /nix/var/nix/profiles/system";
  nixpkgs.config.allowUnfree = true;
  system.stateVersion = lib.mkDefault "26.11";
  system.nixos.distroName = "HeapOS";

  # Compatibility: run ordinary Linux binaries, Flatpaks, AppImages, other distros
  programs.nix-ld.enable = true;
  services.envfs.enable = true;
  services.flatpak.enable = true;
  systemd.services.heap-flathub = {
    description = "Add the Flathub app repository";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.flatpak ];
    script = "flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo";
    serviceConfig = { Type = "oneshot"; Restart = "on-failure"; RestartSec = 60; };
  };
  xdg.portal = { enable = true; extraPortals = [ pkgs.xdg-desktop-portal-gtk ]; config.common.default = lib.mkDefault [ "gtk" ]; };
  programs.appimage = { enable = true; binfmt = true; };
  virtualisation.podman = { enable = true; dockerCompat = true; };

  users.users.${config.heap.user} = {
    isNormalUser = true;
    description = lib.mkDefault config.heap.fullName;
    extraGroups = [ "wheel" "networkmanager" "dialout" "video" "audio" "podman" ];
    linger = true; # user services run without a login
    openssh.authorizedKeys.keys = config.heap.sshKeys;
  };

  # administrators (the wheel group, which the main user is in) use sudo with their own password
  # Wi-Fi power saving makes many laptop chips drop the connection; the little battery it saves is not worth it
  networking.networkmanager.wifi.powersave = lib.mkDefault false;
  security.sudo = { enable = true; wheelNeedsPassword = lib.mkDefault true; };

  networking.networkmanager.enable = lib.mkDefault true;
  time.timeZone = lib.mkDefault config.heap.timeZone;
  i18n.defaultLocale = lib.mkDefault config.heap.locale;
  services.xserver.xkb.layout = lib.mkDefault config.heap.keyboard;
  console.useXkbConfig = true;
  environment.systemPackages = with pkgs; [ git curl rsync btop distrobox tmux ffmpeg nodejs python3 uv jq ];
}
