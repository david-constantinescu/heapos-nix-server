# An ordinary NixOS turned into HeapOS by heap-upgrade. The computer keeps what is its own: the boot loader,
# the disks, the users, the host name and everything else in its old configuration, which heap-upgrade copied
# to local/legacy. HeapOS goes on top of it.
{ lib, ... }:
let
  legacy = ../../local/legacy;
  main = legacy + "/configuration.nix";
  hardware = legacy + "/hardware-configuration.nix";
in {
  imports = if builtins.pathExists main then [ main ] else lib.optional (builtins.pathExists hardware) hardware;
  zramSwap.enable = lib.mkDefault true;
}
