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
        desktop = ./modules/desktop.nix; # adds the GUI
      };
      # `sudo nixos-rebuild switch` looks for this computer by its own name: give its configuration that name too
      nixosConfigurations = let
        named = all:
          let
            here = ./local/config-name;
            machine = ./local/machine.json;
            which = nixpkgs.lib.trim (builtins.readFile here);
            host = (builtins.fromJSON (builtins.readFile machine)).hostName or "";
          in
          if builtins.pathExists here && builtins.pathExists machine && all ? ${which} && host != "" && !(all ? ${host})
          then all // { ${host} = all.${which}; } else all;
        common = [ disko.nixosModules.disko ./modules/base.nix ./modules/server.nix ];
        gui = [ ./modules/desktop.nix ./modules/apps.nix ./modules/agents.nix ];
      in named {
        heap-desktop = host (common ++ gui ++ [ ./hosts/generic { networking.hostName = nixpkgs.lib.mkDefault "heap-desktop"; } ]);
        heap-server = host (common ++ [ ./hosts/generic { networking.hostName = nixpkgs.lib.mkDefault "heap-server"; heap.neverSleep = true; } ]);
        # an ordinary NixOS turned into HeapOS in place: see scripts/upgrade-nixos.sh
        heap-desktop-upgrade = host ([ ./modules/base.nix ./modules/server.nix ./modules/desktop.nix ./modules/apps.nix ./modules/agents.nix ./hosts/upgrade ./hosts/upgrade/desktop.nix ]);
        heap-server-upgrade = host ([ ./modules/base.nix ./modules/server.nix ./hosts/upgrade ]);
        # USB stick with all drivers, your SSH key and this repo
        installer = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit self disko; };
          modules = [ ./installer ];
        };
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
