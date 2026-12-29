{ config, lib, ... }:
let settings = import ../settings.nix;
in {
  networking.hostName = settings.hostname;
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  assertions = [{
    assertion = lib.any (key: builtins.match ".*[^[:space:]].*" key != null)
      config.users.users.root.openssh.authorizedKeys.keys;
    message = "Set at least one non-empty SSH public key in settings.nix before installing.";
  }];
  users.users.root.openssh.authorizedKeys.keys = settings.sshKeys;
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "prohibit-password";
      AllowUsers = [ "root" ];
      AuthenticationMethods = "publickey";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
}
