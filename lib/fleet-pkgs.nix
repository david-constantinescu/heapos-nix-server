# The fleet tools as commands: heap-fleet, heap-app and heap-answers. Plain Python from ../fleet.
{ pkgs, lib ? pkgs.lib }:
let
  src = builtins.path {
    name = "heap-fleet-src";
    path = ../fleet;
    filter = path: _type: !(builtins.elem (baseNameOf path) [ "__pycache__" ".DS_Store" ]);
  };
  tools = lib.makeBinPath (with pkgs; [ openssh podman iproute2 systemd coreutils util-linux util-linux curl ]);
  wrap = name: module: pkgs.writeShellScriptBin name ''
    export PYTHONPATH=${src} PYTHONDONTWRITEBYTECODE=1
    export HEAP_FLEET_WEB=${src}/web HEAP_CATALOG=${src}/catalog.json
    export PATH=${tools}:/run/wrappers/bin:/run/current-system/sw/bin:$PATH
    exec ${pkgs.python3}/bin/python3 -m ${module} "$@"
  '';
in {
  inherit src;
  fleet = wrap "heap-fleet" "heapfleet";
  app = wrap "heap-app" "heapfleet.apps";
  answers = wrap "heap-answers" "heapfleet.answers";
}
