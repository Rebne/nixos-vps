{ lib, ... }: {
  # Enabling is reserved for future implementation and creates no jobs yet.
  options.custom = {
    backups.r2.enable = lib.mkEnableOption "placeholder backup configuration";
    r2.repository = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Shared R2 storage base URL, including the S3 endpoint and bucket.";
      example = "s3:https://ACCOUNT_ID.r2.cloudflarestorage.com/vps-backups";
    };
  };
}
