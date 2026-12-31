{ config, lib, ... }: {
  config = lib.mkIf config.services.cloudflared.enable {

    sops.secrets.cloudflared-token = {
      key = "CLOUDFLARED_TOKEN";
      restartUnits = ["cloudflared.service"];
    };

    systemd.services.cloudflared = {
      description = "Dashboard-managed Cloudflare Tunnel";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        LoadCredential = "token:${config.sops.secrets.cloudflared-token.path}";
        ExecStart = "${config.services.cloudflared.package}/bin/cloudflared tunnel --no-autoupdate --edge-ip-version 4 run --token-file %d/token";
        DynamicUser = true;
        Restart = "on-failure";
      };
    };
  };
}
