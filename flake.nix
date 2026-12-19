{
  description = "HeapOS, NixOS edition";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  inputs.disko = { url = "github:nix-community/disko"; inputs.nixpkgs.follows = "nixpkgs"; };
  outputs = { self, nixpkgs, disko, ... }:
    let
      host = modules: nixpkgs.lib.nixosSystem { system = "x86_64-linux"; inherit modules; };
    in {
      nixosModules = {
        base = ./modules/base.nix;       # both editions of the machine
        server = ./modules/server.nix;   # no GUI
      };
      nixosConfigurations = let
        common = [ disko.nixosModules.disko ./modules/base.nix ./modules/server.nix ];
      in {
        heap-server = host (common ++ [ ./hosts/generic { networking.hostName = nixpkgs.lib.mkDefault "heap-server"; heap.neverSleep = true; } ]);
        # an ordinary NixOS turned into HeapOS in place: see scripts/upgrade-nixos.sh
        heap-server-upgrade = host ([ ./modules/base.nix ./modules/server.nix ./hosts/upgrade ]);
        # the same stick for 64-bit ARM computers that boot by UEFI (not Apple Silicon Macs)
        installer-aarch64 = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit self disko; };
          modules = [ ./installer ];
        };
        # the text-only server medium: ISO of installer/server.nix
        installer-server = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit self disko; };
          modules = [ ./installer/server.nix ];
        };
      };
    };
}
