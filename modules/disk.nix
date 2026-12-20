# The whole disk is erased and laid out from this file (beside other systems, the installer writes
# local/alongside.nix instead)
# (Computers upgraded from another NixOS keep their own disks: there the disko module is not loaded.)
{ config, lib, options, ... }: {
  config = lib.optionalAttrs (options ? disko) { disko.devices.disk = lib.mkIf (config.heap.diskMode == "whole") { main = {
    device = config.heap.disk;
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G"; type = "EF00";
          content = { type = "filesystem"; format = "vfat"; mountpoint = "/boot"; mountOptions = [ "umask=0077" ]; };
        };
        root = {
          size = "100%";
          content =
            let fs = {
              type = "btrfs"; extraArgs = [ "-f" ];
              subvolumes = {
                "/root" = { mountpoint = "/"; mountOptions = [ "compress=zstd" "noatime" ]; };
                "/home" = { mountpoint = "/home"; mountOptions = [ "compress=zstd" "noatime" ]; };
                "/nix" = { mountpoint = "/nix"; mountOptions = [ "compress=zstd" "noatime" ]; };
              };
            };
            in if config.heap.encrypt then {
              type = "luks"; name = "heaproot"; passwordFile = "/tmp/heap-luks-key";
              settings.allowDiscards = true; content = fs;
            } else fs;
        };
      };
    };
  };
}; };
}
