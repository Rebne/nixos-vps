#!/usr/bin/env bash
set -euo pipefail
target=$1
printf 'WARNING: Installation erases ALL data on /dev/sda at %s and reboots it.\n' "$target" >&2
exec nix --extra-experimental-features 'nix-command flakes' run \
    --inputs-from . nixos-anywhere -- \
    --flake '.#hetzner-install' --target-host "$target" --build-on remote
