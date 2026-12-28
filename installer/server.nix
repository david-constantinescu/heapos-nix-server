# The HeapOS Server install medium: a text console, no desktop, like the install images of Ubuntu Server or
# Fedora Server. It starts a text wizard, and when the boot parameter heap.answers=SOURCE is present it
# installs by itself from an answers file (see docs/server-install.md).
{ config, pkgs, lib, modulesPath, self, disko, ... }:
let
  fleet = import ../lib/fleet-pkgs.nix { inherit pkgs lib; };
  engine = pkgs.writeShellScriptBin "heap-install" ''
    export PATH=${lib.makeBinPath (with pkgs; [ coreutils util-linux gnused jq git curl gawk gptfdisk parted dosfstools btrfs-progs e2fsprogs ntfs3g cryptsetup kbd ckbcomp networkmanager fleet.answers ])}:/run/wrappers/bin:/run/current-system/sw/bin:$PATH
    ${builtins.readFile ../scripts/install.sh}
  '';
  remote = pkgs.writeShellScriptBin "heap-remote" ''
    export PATH=${lib.makeBinPath (with pkgs; [ coreutils gnused gawk iproute2 shadow ])}:/run/wrappers/bin:/run/current-system/sw/bin:$PATH
    ${builtins.readFile ../scripts/remote.sh}
  '';
  auto = pkgs.writeShellScriptBin "heap-autoinstall" ''
    export PATH=${lib.makeBinPath (with pkgs; [ coreutils gnused jq curl systemd fleet.answers ])}:/run/current-system/sw/bin:${engine}/bin:$PATH
    ${builtins.readFile ../scripts/autoinstall.sh}
  '';
in {
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-base.nix"
    ../modules/options.nix
    ../modules/region.nix
    ../modules/drivers.nix
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;
  heap.user = "nixos";
  users.users.nixos.openssh.authorizedKeys.keys =
    builtins.filter (lib.hasPrefix "ssh-") (lib.splitString "\n" (builtins.readFile ./authorized_keys));

  environment.etc."heap".source = builtins.path {
    name = "heap-source";
    path = self;
    filter = path: _type: !(builtins.elem (baseNameOf path) [ "tests" "extras" "__pycache__" ".git" "local" ]);
  };
  environment.etc."heap-live".text = "live\n";
  environment.systemPackages = [ pkgs.git pkgs.jq pkgs.tmux disko.packages.${pkgs.stdenv.hostPlatform.system}.disko engine remote auto fleet.answers ];

  # unattended: heap.answers=... on the boot line
  systemd.services.heap-autoinstall = {
    description = "Unattended HeapOS install (only with heap.answers= on the boot line)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "NetworkManager.service" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.nix pkgs.nixos-install-tools ];
    serviceConfig = { Type = "oneshot"; ExecStart = "${auto}/bin/heap-autoinstall"; StandardOutput = "journal+console"; StandardError = "journal+console"; TimeoutStartSec = "infinity"; };
  };

  # the first sign-in on the console starts the text installer (Ctrl-C leaves it)
  environment.loginShellInit = ''
    if [ "$(tty)" = /dev/tty1 ] && [ ! -e /tmp/heap-install-offered ] && ! grep -q 'heap.answers=' /proc/cmdline; then
      touch /tmp/heap-install-offered
      echo
      echo "Welcome to the HeapOS Server installer. Press Ctrl-C to get a shell instead."
      sudo heap-install heap-server || true
    fi
  '';

  system.nixos.distroName = "HeapOS Server";
  networking.hostName = "heap-server-installer";
  networking.networkmanager.enable = true;
  services.openssh.settings = { PasswordAuthentication = lib.mkForce true; PermitEmptyPasswords = lib.mkForce false; PermitRootLogin = lib.mkForce "no"; };
  services.avahi = { enable = true; nssmdns4 = true; settings.publish = { "disable-publishing" = false; "publish-addresses" = true; }; };
  zramSwap.enable = true;
  console.earlySetup = true;

  image.baseName = lib.mkForce "heap-server-live-${config.system.nixos.release}-x86_64";
  isoImage.volumeID = lib.mkForce "HEAP_INSTALL";
  isoImage.squashfsCompression = "zstd -Xcompression-level 6";
  isoImage.grubTheme = import ../lib/grub-theme.nix { inherit pkgs; wallpaper = ../assets/wallpapers/grand-canyon-evening.jpg; logo = ../apps/installer/logo.svg; };
  boot.consoleLogLevel = 6;
  boot.kernelParams = [ "systemd.show_status=true" ];

  services.getty.helpLine = lib.mkForce ''

    HeapOS Server installer.  Install: heap-install    Remote: heap-remote on    Wi-Fi: nmtui
    Unattended: add heap.answers=ADDRESS to the boot line (see docs/server-install.md)
  '';
}
