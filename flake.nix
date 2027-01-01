{
  description = "A NixOS VPS configuration";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  inputs.nixos-anywhere = {
    url = "github:nix-community/nixos-anywhere/26a98f434e2b418f5177cab3fbe366a703645e0f";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.disko.follows = "disko";
  };

  outputs = { nixpkgs, sops-nix, disko, ... }:
  let
    hetznerHardware = [ disko.nixosModules.disko ./install/hetzner-hardware.nix ];
    mkVps = settings: extraModules: nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        sops-nix.nixosModules.sops
        ({ lib, ... }: {
          networking.hostName = lib.mkDefault settings.hostname;
          users.users.admin = {
            openssh.authorizedKeys.keys = lib.mkDefault settings.sshKeys;
            hashedPassword = lib.mkDefault settings.hashedPassword;
          };
          custom.networking.access = lib.mkDefault settings.access;
          custom.backups.r2.enable = lib.mkDefault settings.backups.r2.enable;
          custom.r2.repository = lib.mkDefault settings.r2.repository;
          services.tailscale.enable = lib.mkDefault settings.tailscale.enable;
          services.cloudflared = {
            enable = lib.mkDefault settings.cloudflared.enable;
          };
        })
        ./configuration.nix
      ] ++ extraModules;
    };
  in {
    nixosConfigurations = {
      hetzner = mkVps (import ./settings.nix) hetznerHardware;
      hetzner-install = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = hetznerHardware ++ [ ./install/hetzner.nix ];
      };
    };
  };
}
