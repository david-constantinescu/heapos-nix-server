# The desktop edition brings its own login screen and desktop, so those of the old system step aside.
{ lib, ... }: {
  services.displayManager.gdm.enable = lib.mkForce false;
  services.displayManager.sddm.enable = lib.mkForce false;
  services.xserver.displayManager.lightdm.enable = lib.mkForce false;
  services.desktopManager.gnome.enable = lib.mkForce false;
  services.desktopManager.plasma6.enable = lib.mkForce false;
}
