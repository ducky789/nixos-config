{
  description = "NixOS flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    elephant.url = "github:abenz1267/elephant";
    walker = {
      url = "github:abenz1267/walker";
      inputs.elephant.follows = "elephant";
    };
    awww.url = "git+https://codeberg.org/LGFae/awww";
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-code-nix.url = "github:sadjow/claude-code-nix";
    analyzer = {
      url = "github:ducky789/analyzer";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    repo-viewer = {
      url = "github:ducky789/repo-viewer";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Local project: only committed files are used (git+file)
    vvchanger = {
      url = "git+file:///home/sam/Desktop/voicechanger";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      ...
    }:
    let
      username = "sam";
      specialArgs = { inherit inputs username; };
    in
    {
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        inherit specialArgs;
        modules = [
          ./configuration.nix
          ./hardware-configuration.nix
          home-manager.nixosModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              extraSpecialArgs = specialArgs;
              users.${username} = import ./home.nix;
            };
          }
        ];
      };
    };
}
