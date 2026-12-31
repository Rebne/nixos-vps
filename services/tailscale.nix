{ config, lib, ... }:
{
  config = lib.mkIf config.services.tailscale.enable {
    # Requires an encrypted TAILSCALE_AUTH_KEY entry in sops.defaultSopsFile.
    sops.secrets.tailscale-auth-key = {
      key = "TAILSCALE_AUTH_KEY";
      restartUnits = ["tailscaled-autoconnect.service"];
    };

    services.tailscale = {
      openFirewall = true;
      authKeyFile = config.sops.secrets.tailscale-auth-key.path;
      extraUpFlags = ["--hostname=${config.networking.hostName}"];
      extraSetFlags = ["--hostname=${config.networking.hostName}"];
    };
  };
}
