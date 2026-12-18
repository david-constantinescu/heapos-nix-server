# Any 64-bit PC with UEFI. Disk, user and hardware come from local/, written by the installer.
{ ... }: {
  boot.loader.systemd-boot = { enable = true; configurationLimit = 10; };
  boot.loader.efi.canTouchEfiVariables = true;
  zramSwap.enable = true;
}
