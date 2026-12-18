# The extra drivers picked in Settings, Drivers (heap.drivers). The list is apps/settings/drivers.json.
{ config, lib, pkgs, ... }:
let
  catalog = (builtins.fromJSON (builtins.readFile ../apps/settings/drivers.json)).drivers;
  wanted = builtins.filter
    (d: builtins.elem d.id config.heap.drivers && (config.heap.nonfree || !(d.unfree or false)))
    catalog;

  # a package that is gone, broken or not for this processor is left out instead of stopping the build
  usable = set: name:
    let result = builtins.tryEval (
      let package = set.${name} or null;
      in if package != null && !(package.meta.broken or false) && lib.meta.availableOn pkgs.stdenv.hostPlatform package
         # asking for drvPath is what makes nixpkgs refuse a package, so ask inside tryEval
         then builtins.seq package.drvPath package else null);
    in if result.success then result.value else null;
  packages = key: set: lib.concatMap
    (d: lib.concatMap (name: lib.optional (usable set name != null) (usable set name)) (lib.toList (d.${key} or [ ])))
    wanted;

  has = option: builtins.any (d: (d.option or "") == option) wanted;
  missing = builtins.filter
    (d: builtins.any (name: usable config.boot.kernelPackages name == null) (lib.toList (d.kernel or [ ])))
    wanted;
in {
  boot.extraModulePackages = packages "kernel" config.boot.kernelPackages;
  services.printing.drivers = packages "print" pkgs;
  hardware.sane = lib.mkIf (packages "scan" pkgs != [ ]) { enable = true; extraBackends = packages "scan" pkgs; };

  # only ever switched on: other modules switch some of these on for every desktop
  hardware.xone.enable = lib.mkIf (has "xone") true;
  hardware.steam-hardware.enable = lib.mkIf (has "steam") true;
  hardware.openrazer = lib.mkIf (has "razer") { enable = true; users = [ config.heap.user ]; };
  hardware.opentabletdriver.enable = lib.mkIf (has "tablet") true;
  hardware.facetimehd.enable = lib.mkIf (has "facetimehd") true;
  services.fprintd.enable = lib.mkIf (has "fingerprint") true;

  warnings = map (d: "HeapOS: the driver for ${d.name} does not work with this kernel and was left out.") missing;
}
