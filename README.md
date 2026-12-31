# NixOS VPS

A starting configuration for a NixOS VPS, with optional Tailscale and Cloudflare Tunnel integration.

## Table of contents

2. [Setup](#setup)
3. [Deploying a service](#deploying-a-service)
4. [Managing secrets](#managing-secrets)
5. [Enabling Tailscale](#enabling-tailscale)
6. [Cloudflare Tunnel](#cloudflare-tunnel)
7. [Local building on macOS](#local-building-on-macos)
8. [Building on a separate machine](#building-on-a-separate-machine)
9. [Trusted builds](#trusted-builds)
10. [Hetzner Cloud installation](#hetzner-cloud-installation)

## Hetzner Cloud installation

Use an **x86_64 Hetzner Cloud** instance with **public IPv4** (IPv6 is disabled),
Linux rescue with root SSH key access on TCP 22, and local tools from
[Requirements](#requirements).

Follow [Prepare your configuration](#2-prepare-your-configuration) once upfront:
set `sshKeys` and `hashedPassword` in `settings.nix`, keep `hostname = "vps"`
and `access = "public"`, and leave optional services disabled.

**Installation permanently erases the entire `/dev/sda` disk and reboots the server,
without a confirmation prompt.** Back up anything needed first. Do not use
installation for updates.

Run locally from the repository, replacing `x.x.x.x` with the server's IPv4:

```sh
just install root@x.x.x.x
```

Installation builds on the server; no local Linux builder is needed for this step.
After reboot, bootstrap secrets and deploy:

```sh
just bootstrap vps root@x.x.x.x
git add secrets/vps.json
just deploy root@x.x.x.x
```

On macOS without a local Linux builder, use `just deploy root@x.x.x.x hetzner target` instead.
For later updates, use `just deploy admin@x.x.x.x`; keep your selected builder
(`just deploy admin@x.x.x.x hetzner target` for server-side builds).

Normal SSH host-key checking remains enabled. Deployment disables new root SSH
logins; retain Hetzner console access.

## Setup

### Requirements

On your local machine, you need:

- **Nix**, with `nix-command` and `flakes` enabled. Nix can be installed on any
  standard Linux distribution; your local machine does not need to run NixOS.
  On **macOS**, follow the
  [Lix installation instructions](https://lix.systems/install/). Lix provides
  the `nix` command used throughout this guide.
- **just**, to run the bootstrap and deployment recipes. With Nix installed,
  start a shell containing it:

    ```sh
    nix shell nixpkgs#just
    ```

    Run the guide's commands from that shell.

- **Git**, **Bash**, and an **SSH client**, plus SSH access to your VPS.
- A terminal editor available through `EDITOR` or `SOPS_EDITOR` for managing
  secrets. For example:

    ```sh
    export EDITOR=nano
    ```

Check that Nix and just are available:

```sh
nix --version
just --version
```

See [Building on a separate machine](#building-on-a-separate-machine).

### 2. Prepare your configuration

Clone the repository on your local machine:

```sh
git clone https://github.com/dreamsofcode-io/nixos-vps.git
cd nixos-vps
```

Run the remaining commands from this directory unless noted otherwise.

Edit `settings.nix` before deploying. This is the main place to configure your server:

- Add your public SSH key to `sshKeys`. For example, copy the contents of
  `~/.ssh/id_ed25519.pub` into a quoted entry in that list. Use your public
  key (`.pub`), never your private key. The list starts empty; add your key
  before deploying so you can log in as `admin`.
- Generate an admin password hash:

    ```sh
    nix run nixpkgs#mkpasswd -- --method=yescrypt
    ```

    Put the result in `hashedPassword`. Do not leave it empty. You will use this
    password for sudo; SSH login uses your key.

- Set `hostname`. The examples below use `"vps"`.
- Keep public access until you have confirmed that Tailscale is connected and
  you can SSH through it:

    ```nix
    access = "public";
    ```

The build fails unless the admin account has both a non-empty password hash and
at least one non-empty SSH public key. Whitespace-only values and the locked
password markers `!`, `!!`, and `*` do not satisfy these requirements.

### 3. Bootstrap secrets

Bootstrap an encrypted secrets file for every VPS before its first deployment,
even if you are not enabling Tailscale or Cloudflare Tunnel yet:

```sh
just bootstrap vps root@x.x.x.x
```

Replace `x.x.x.x` with your VPS's public IP address. Use an account that already
exists on the server; `root` is shown for an initial deployment. If `admin`
already exists, use `admin@x.x.x.x` instead. Verify the SSH host fingerprint
when connecting for the first time.

The first argument is `hostname` from `settings.nix`. Bootstrap uses it to
name `secrets/vps.json`; it does not evaluate the NixOS configuration.

The command creates or reuses a local age key at
`${XDG_CONFIG_HOME:-~/.config}/sops/age/keys.txt` (or `SOPS_AGE_KEY_FILE`, if set),
reads the VPS's public SSH host key, and opens SOPS in your editor. New secrets
files are encrypted for both your local age key and the VPS host key. Keep a
backup of your local private age key outside this repository.

New files start as an empty JSON object:

```json
{}
```

Leave it empty if you do not have secrets to add yet, or add JSON entries for
your applications. Close the editor to finish; making no changes is valid.

If you are enabling an optional service now, add its credentials too:

- `TAILSCALE_AUTH_KEY`: your Tailscale auth key as a JSON string.
- `CLOUDFLARED_CREDENTIALS`: the tunnel credentials JSON encoded as a JSON
  string, for the tunnel configured by `cloudflared.tunnelId` in `settings.nix`.

Save and close the editor. Enable optional services using the
[Tailscale](#enabling-tailscale) or [Cloudflare Tunnel](#cloudflare-tunnel)
instructions when needed. Stage the encrypted file so the Git-backed flake
includes it:

```sh
git add secrets/vps.json
```

Running bootstrap again edits the existing file without changing its encryption
recipients. Keep this file as the server's secrets store and add credentials as
you deploy services; see [Managing secrets](#managing-secrets).

## Deploying a service

After setup, define services in Nix and use the deployment recipe to apply changes.
Here is where each part belongs:

| Path                      | Purpose                                                         |
| ------------------------- | --------------------------------------------------------------- |
| `settings.nix`            | Hostname, admin access, and optional-service switches           |
| `configuration.nix`       | Imports modules and configures the base system                  |
| `modules/containers.nix`  | Docker or Podman container definitions; already imported        |
| `services/`               | Automatically imported application and optional-service modules |
| `modules/`                | Automatically imported base-system modules                      |
| `secrets/<hostname>.json` | Encrypted application and service credentials                   |

`configuration.nix` imports `services/` and `modules/` through their
`default.nix` files. They automatically discover sibling `.nix` files and
subdirectories containing a `default.nix`, in filename order. Each directory's
own `default.nix` is excluded from discovery.

Put application modules in `services/` and shared system modules in `modules/`.
New modules must be staged in Git before deployment; no imports-list edit is
needed. Every discovered module is evaluated, so optional services should use
an enable option to control whether they run. To keep a file out of discovery,
move it outside these directories or use a non-`.nix` extension.

`services/` already contains the Tailscale and Cloudflare modules. Container
definitions can also live here if you prefer one file per application. The
Docker example below uses the existing `modules/containers.nix`; the systemd
example adds a module in `services/`.

The examples below are alternatives: each runs a web server on
`127.0.0.1:8080`. Choose one, or assign different ports if using both.

### Docker

Replace the contents of `modules/containers.nix` with:

```nix
{ ... }: {
  virtualisation.oci-containers = {
    backend = "docker";
    containers.web = {
      image = "nginx:stable";
      ports = ["127.0.0.1:8080:80"];
    };
  };
}
```

NixOS enables Docker and creates `docker-web.service` to run the container.
For your own application, replace the image and container port, and add persistent
volumes if it stores data. To use Podman instead, change the backend:

```nix
virtualisation.oci-containers.backend = "podman";
```

Its unit is named `podman-web.service`.

### systemd

For a process running directly on the host, create `services/example-web.nix`:

```nix
{ pkgs, ... }: {
  systemd.services.example-web = {
    description = "Example web server";
    wantedBy = ["multi-user.target"];
    after = ["network.target"];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python -m http.server 8080 --bind 127.0.0.1";
      DynamicUser = true;
      StateDirectory = "example-web";
      WorkingDirectory = "/var/lib/example-web";
      Restart = "on-failure";
    };
  };
}
```

The module is discovered automatically. Stage the new file so the Git-backed
flake can include it:

```sh
git add services/example-web.nix
```

Replace the example command with your application's executable and arguments.
Prefer a built-in NixOS service module when your application has one; it usually
handles users, directories, and service configuration for you. Those options
can also live in an automatically discovered module under `services/`.

### Apply and inspect changes

After deployment, test the server:

```sh
ssh admin@x.x.x.x 'curl http://127.0.0.1:8080'
```

The Docker example returns the nginx welcome page; the systemd example returns
a directory listing. Both should return an HTTP response.

To inspect the Docker example on the VPS:

```sh
sudo systemctl status docker-web.service
sudo journalctl -u docker-web.service -n 50 --no-pager
```

Use `example-web.service` for the systemd example. Both examples listen only on
localhost. To reach them from your local machine during development:

```sh
ssh -L 8080:127.0.0.1:8080 admin@x.x.x.x
```

Open `http://127.0.0.1:8080` locally while that connection is open. To publish the
application, follow [Cloudflare Tunnel](#cloudflare-tunnel). Add application
credentials using [Managing secrets](#managing-secrets).

### Update or remove a service

To update a container, change its image tag or digest and deploy again. To update
a host service, change its module or package input and deploy again. Editing
files locally does not change the running VPS until you deploy.

To remove a container, remove its definition from `modules/containers.nix`. To
remove an application module, delete its file from `services/` and stage the
deletion. Deploy again to stop and remove the service. Existing data is governed
by its storage configuration; container volumes and systemd state directories
are not deleted by removing the module.

## Managing secrets

Setup creates `secrets/<hostname>.json`, encrypted for your local age key and the
VPS's SSH host key. Keep application passwords, API tokens, and service
credentials here. Nix contains secret names and runtime paths; secret values
stay in SOPS until they are decrypted on the VPS.

### Required secrets

| Key                       | Value                                      | Required when                |
| ------------------------- | ------------------------------------------ | ---------------------------- |
| `TAILSCALE_AUTH_KEY`      | Tailscale auth key                         | Tailscale is enabled         |
| `CLOUDFLARED_CREDENTIALS` | Tunnel credentials JSON stored as a string | Cloudflare Tunnel is enabled |

#### CLOUDFLARED_CREDENTIALS format

```json
{
    "AccountTag": "<cloudflare-account-id>",
    "TunnelSecret": "<base64-encoded-tunnel-secret>",
    "TunnelID": "<tunnel-uuid>"
}
```

### Sync from Doppler on your workstation

First run [bootstrap](#3-bootstrap-secrets) for this hostname. Sync requires the
existing encrypted snapshot and preserves its age recipients. From this
repository, obtain the Doppler CLI using the same Nix shell workflow as the
other tools, then authenticate and select your project and config:

```sh
nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#doppler
doppler login
doppler setup
just sync-secrets
```

The hostname defaults to `vps`; use `just sync-secrets HOSTNAME` for another host.

### Add or edit secrets directly with SOPS

Reopen the server's secrets file using the same bootstrap command:

```sh
just bootstrap vps admin@x.x.x.x
```

Use your configured hostname and current SSH address, including the Tailscale
address if public access is disabled. Add entries without removing existing
ones. For example:

```json
{
    "API_KEY": "YOUR_APPLICATION_API_KEY",
    "APP_ENV": "API_KEY=YOUR_APPLICATION_API_KEY\n"
}
```

These illustrate two ways to supply credentials; use the format your application
expects. SOPS encrypts the values when you save. Only the encrypted file belongs
in Git; do not put plaintext credentials in Nix files or container `environment`.

### Give a service access to a secret

For an existing systemd service called `my-app`, add this inside the module body
in `configuration.nix` (which already accepts `config`):

```nix
sops.secrets.api-key = {
  key = "API_KEY";
  restartUnits = ["my-app.service"];
};

systemd.services.my-app.serviceConfig.LoadCredential =
  "api-key:${config.sops.secrets.api-key.path}";
```

SOPS decrypts the value to `/run/secrets/api-key`, readable only by root by
default. systemd gives the service its own credential file at
`$CREDENTIALS_DIRECTORY/api-key`. Configure the application to read that file;
`LoadCredential` does not create an environment variable containing the value.
The service restarts when the secret changes.

For an existing Docker container called `my-app`, use the `APP_ENV` entry as an
environment file. Declare it in `configuration.nix`:

```nix
sops.secrets.app-env = {
  key = "APP_ENV";
  restartUnits = ["docker-my-app.service"];
};

virtualisation.oci-containers.containers.my-app.environmentFiles = [
  config.sops.secrets.app-env.path
];
```

The container must already have an image configured in `modules/containers.nix`. Docker
loads the decrypted file as environment variables when it starts the container.
For Podman, use `podman-my-app.service` in `restartUnits` instead.

Stage the encrypted file and deploy to apply new declarations or changed values:

```sh
git add secrets/vps.json
```

### Keep access to your secrets

Back up `${XDG_CONFIG_HOME:-~/.config}/sops/age/keys.txt` (or your custom
`SOPS_AGE_KEY_FILE`) outside the repository. It lets you edit and recover secrets
if the VPS is lost. An encrypted secrets file alone is not enough to recover them.
Bootstrap preserves existing encryption recipients; replacing the VPS or changing
keys requires explicitly updating recipients with SOPS. When rotating a service
credential, update its value in the editor, save, and deploy again.

## Enabling Tailscale

Tailscale is optional. The examples below assume setup is complete and you can
SSH as `admin`. Replace `vps` with your configured hostname when editing secrets.

Install Tailscale on your local machine and connect it to your tailnet. Create
an auth key in the [Tailscale admin console](https://login.tailscale.com/admin/settings/keys).
For one persistent VPS, use a non-ephemeral, single-use key. See
[Tailscale's auth key documentation](https://tailscale.com/docs/features/access-control/auth-keys)
for key options and device approval requirements.

Open your encrypted secrets file:

```sh
just bootstrap vps admin@x.x.x.x
```

Add the auth key as a top-level JSON entry, preserving any existing secrets:

```json
{
    "TAILSCALE_AUTH_KEY": "YOUR_TAILSCALE_AUTH_KEY"
}
```

In `settings.nix`, change the existing settings to:

```nix
tailscale.enable = true;
access = "public";
```

Stage the encrypted file and deploy:

```sh
git add secrets/vps.json
ssh admin@x.x.x.x 'tailscale status; tailscale ip -4'
```

Approve the device in the Tailscale console if your tailnet requires it. From
your local machine, test SSH using the returned Tailscale IP:

```sh
ssh admin@100.x.y.z
```

This uses ordinary OpenSSH over Tailscale and the public key in `settings.nix`;
it does not enable Tailscale SSH. Your tailnet policy must allow the connection.

After this works, restrict access in `settings.nix`:

```nix
access = "tailscale";
```

Open a new SSH connection through Tailscale to verify access. Future deploy and
bootstrap commands should use the Tailscale address, or the server's MagicDNS
name if enabled. This mode closes public host-service ports and trusts the
Tailscale interface; it does not restrict forwarded container traffic or
prevent Cloudflare Tunnel from publishing an application.

## Cloudflare Tunnel

Cloudflare Tunnel is optional and can be enabled after setup.

This module uses a **locally managed tunnel** with a credentials JSON file,
not a dashboard-managed tunnel token. You need a domain on Cloudflare. Follow
[Cloudflare's locally managed tunnel guide](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/local-management/create-local-tunnel/)
to authorize your account and create a tunnel. On your local machine:

```sh
nix shell nixpkgs#cloudflared nixpkgs#jq
cloudflared tunnel login
cloudflared tunnel create vps
```

Record the tunnel UUID and credentials file path printed by the command.
Encode that file as a JSON string for SOPS (replace the example path):

```sh
jq -Rs . "$HOME/.cloudflared/TUNNEL_UUID.json"
```

Open your encrypted secrets file:

```sh
just bootstrap vps admin@x.x.x.x
```

Add a top-level entry named `CLOUDFLARED_CREDENTIALS`.
Paste the entire quoted output from `jq` as its value. Preserve existing
entries. Only the SOPS-encrypted file belongs in Git; keep the original tunnel
credentials and account certificate outside the repository.

Update the existing block in `settings.nix`:

```nix
cloudflared = {
  enable = true;
  tunnelId = "TUNNEL_UUID";
};
```

Add a route inside the module body in `configuration.nix`, using the same UUID:

```nix
services.cloudflared.tunnels."TUNNEL_UUID".ingress = {
  "app.example.com" = "http://127.0.0.1:8080";
};
```

Replace the hostname and upstream address with your application. It must
already be running on the VPS at that address. Without ingress routes, the
tunnel's default response is HTTP 404.

Create the DNS route from your local machine:

```sh
cloudflared tunnel route dns TUNNEL_UUID app.example.com
```

Stage the encrypted secrets and deploy using your current SSH address:

```sh
git add secrets/vps.json
```

Use the Tailscale address instead if you have restricted host access. Visit
`https://app.example.com` to check the application. This publishes the app;
configure application authentication or Cloudflare Access if it should be private.
To inspect tunnel logs, run this on the VPS with your real UUID:

```sh
sudo journalctl -u cloudflared-tunnel-TUNNEL_UUID.service -n 50 --no-pager
```

## Local building on macOS

Nix on macOS cannot natively build the Linux system used by this VPS. You need a
Linux VM or a separate Linux builder that supports **`x86_64-linux`**. Intel Macs
can virtualize that architecture directly. Apple Silicon normally runs an
`aarch64-linux` VM, so it also needs x86_64 emulation or translation; an ARM Linux
VM alone is not enough.

### Set up a nix-darwin Linux builder

[nix-darwin provides `nix.linux-builder`](https://github.com/nix-darwin/nix-darwin/blob/master/modules/nix/linux-builder.nix)
to manage a local Linux builder VM and register it with your Mac's Nix daemon.
This requires an existing nix-darwin setup that manages the Nix installation;
follow the [upstream builder prerequisites](https://github.com/NixOS/nixpkgs/blob/master/doc/packages/darwin-builder.section.md).

First, add this to **your Mac's nix-darwin configuration**, keeping the builder's
default configuration for its initial bootstrap:

```nix
nix.linux-builder.enable = true;
```

Apply your Mac's configuration with its usual command, for example:

```sh
sudo darwin-rebuild switch --flake /path/to/your/mac-config#YOUR_MAC_NAME
```

On an Intel Mac, the default builder supports `x86_64-linux`. On Apple Silicon,
get the default ARM Linux builder running first, then add these options to your
Mac's configuration and apply it again:

```nix
nix.linux-builder.systems = ["aarch64-linux" "x86_64-linux"];
nix.linux-builder.config.boot.binfmt.emulatedSystems = ["x86_64-linux"];
```

This advertises x86_64 support to the Mac's Nix daemon and enables emulation
inside the Linux VM. Merely adding `x86_64-linux` to the advertised systems does
not enable emulation. Keep the initial bootstrap separate from this customization
so the default builder can build the customized VM.

### Verify and deploy

From this repository on your Mac, run a small Linux build that cannot be
substituted from a cache:

```sh
nix build --impure --no-link --print-build-logs --expr '
  let
    flake = builtins.getFlake (toString ./.);
    pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  in pkgs.runCommand "linux-builder-check" { allowSubstitutes = false; }
    "uname -m | tee $out"
'
```

Leave the builder argument as its default, `local`: your Mac's Nix daemon sends
Linux derivations to the registered VM and receives the outputs into its local
store. Deployment then transfers the completed system to the VPS and activates
it there. Emulated builds may be slower than a native x86_64 Linux builder; you
can select a separate machine such as `zenbox` using the next section instead.

## Building on a separate machine

By default, deployment builds through your local Nix installation. Local
builds use the local store and any builders configured with Nix. The build must
support this flake's `x86_64-linux` target. A native x86_64 Linux machine can build
directly; macOS or ARM Linux needs a compatible Linux VM, configured builder,
or emulation. Deployment does not automatically configure cross-compilation or
fall back to the VPS when local building is unavailable.

To select a separate builder, install Nix with `nix-command` and `flakes` enabled
on an x86_64 Linux machine and verify SSH access from your local machine:

```sh
ssh zenbox 'uname -m; nix --version'
```

The builder can be `user@builder.example.com` or an `ssh-ng://` store URL.
The builder account needs access to its Nix store and permission to accept the
build inputs. Nix's remote-store permission errors must be resolved on that
builder before it can be used. Both the builder and the VPS must be reachable
from your local machine.

With an explicit remote builder, intermediate outputs stay on that builder.
Only the completed system's runtime closure is streamed through your local
machine to the VPS. Cache substitution reduces the paths transferred, and no
local Linux build is required.

## Trusted builds

This configuration adds `admin` to `nix.settings.trusted-users`, alongside
`root`. Deployment can therefore import the selected builder's unsigned outputs
as `admin`, then use sudo for activation. There is no signing-key setup.

**A trusted Nix user has root-equivalent privileges without a sudo password.**
Use this account only for server administration, and select only builders you
trust to produce the server's system. SSH authenticates the connection and
protects the transfer; it does not verify whether a build is safe to run.

The copy command uses `--no-check-sigs` for that deployment only. Global
signature checking remains enabled for normal Nix operations. This setting
does not change SSH authentication or grant other users Nix trust.
