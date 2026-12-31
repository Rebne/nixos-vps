#!/usr/bin/env bash
set -euo pipefail

secrets_file="secrets/${1:-vps}.json"
recipients=$(jq -r '.sops.age | map(.recipient) | join(",")' "$secrets_file")

umask 077
sync_tmp=$(mktemp "secrets/.sync.XXXXXX")
trap 'rm -f -- "$sync_tmp"' EXIT

doppler secrets download --no-file --format json --no-fallback |
    jq 'del(.DOPPLER_PROJECT, .DOPPLER_ENVIRONMENT, .DOPPLER_CONFIG)' |
    sops --encrypt --input-type json --output-type json \
        --age "$recipients" /dev/stdin > "$sync_tmp"

mv -- "$sync_tmp" "$secrets_file"
echo "Synced Doppler secrets to $secrets_file. Review and stage it before deploying."
