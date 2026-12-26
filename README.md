# Claude Code + Tailscale container

A Docker image for a headless [Claude Code](https://claude.com/claude-code) CLI
that you reach over your tailnet with Tailscale SSH. CI publishes it to
`ghcr.io/msfrox/claude-code-tailscale` (public, `linux/amd64` only).

## What it does

- Joins your tailnet as its own node, with Tailscale SSH on. No ports to publish.
- Ships Node 24 (`node:24-bookworm`), Claude Code, Tailscale, GitHub CLI, `jq`,
  `ripgrep`, `less`, `curl`, the OpenSSH client and `sudo`.
- Lets the `node` user update Claude Code at runtime (`/usr/local` npm folders
  belong to `node`).
- Gives `node` **passwordless sudo**. Treat anyone who can SSH in as root in the
  container.
- Drops interactive root shells (such as `docker exec -it claude-code bash`) into
  `node`, so there is one home folder and one Claude login. For a real root shell:
  `docker exec -e STAY_ROOT=1 -it claude-code bash`.
- Optionally runs [Remote Control](#remote-control), so you can drive it from a
  phone or browser.

## Run it

You need a Linux `amd64` host with Docker Engine, the Compose plugin and
`/dev/net/tun`, and a Tailscale account.

```bash
# not run on 25 Dec 2026: starts a container and joins a tailnet
git clone https://github.com/msfrox/claude-code-tailscale
cd claude-code-tailscale
cp .env.example .env          # edit if you want
docker compose pull
docker compose up -d
docker compose logs -f        # shows the login URL if TS_AUTHKEY is blank
```

Then connect:

```bash
ssh node@claude-code
claude
```

Name the user: plain `ssh claude-code` tries your local username. Your tailnet
policy must allow Tailscale SSH to this node.

`TS_AUTHKEY` (Tailscale admin console, **Settings, Keys**) is only needed for the
first join. After that the identity lives in `/var/lib/tailscale`.

To build locally instead of pulling: `docker compose build`, then
`docker compose up -d`.

Other hosts (plain `docker run`, Portainer, Unraid): [docs/hosts.md](docs/hosts.md).

### Settings

Set these in `.env`, or in your stack's environment.

| Name | Default | What it does |
|---|---|---|
| `TS_HOSTNAME` | `claude-code` | Tailnet name of the node |
| `TS_AUTHKEY` | blank | Unattended first join |
| `TS_EXTRA_ARGS` | blank | Extra flags for `tailscale up`, such as `--advertise-routes=192.0.2.0/24` |
| `WORKSPACE_PATH` | `./projects` | Host folder mounted at `/workspace` |
| `TAILSCALE_PATH` | named volume | Host folder for `/var/lib/tailscale` |
| `HOME_PATH` | named volume | Host folder for `/home/node` |
| `RC_ENABLE` | off | `1` starts Remote Control |
| `RC_NAME` | `TS_HOSTNAME` | Session title shown in the app |
| `RC_DIR` | `/workspace` | Folder Remote Control serves |
| `RC_EXTRA_ARGS` | blank | Extra flags for `claude remote-control` |

The two `EXTRA_ARGS` values are split on spaces, so a value cannot contain one.

The entrypoint always passes `--ssh --hostname=$TS_HOSTNAME --accept-dns=false`
to `tailscale up`.

### Required container settings

- Capability `NET_ADMIN` and device `/dev/net/tun`. Without them Tailscale, your
  way in, does not work.
- Persistent `/var/lib/tailscale`. Without it you join again after every recreate.

### Using host bind mounts instead of named volumes

Set `TAILSCALE_PATH`, `HOME_PATH` or `WORKSPACE_PATH` to host paths. Moving an
existing `/var/lib/tailscale` folder across keeps the same tailnet machine.
Moving `/home/node` keeps your Claude login and config.

The `node` user is uid 1000. Make a mounted workspace writable by it, or you will
need `sudo` inside `/workspace`.

## Remote Control

Shows the container as a session at [claude.ai/code](https://claude.ai/code) and
in the Claude mobile app. Log in once as `node` (`claude`, then `/login`), set
`RC_ENABLE=1`, and recreate the container. Requirements and behaviour:
[docs/remote-control.md](docs/remote-control.md).

## How it is built

| File | Role |
|---|---|
| `Dockerfile` | Packages, sudo rule, root-to-node drop, Claude Code |
| `entrypoint.sh` | Starts `tailscaled`, runs `tailscale up`, then Remote Control if asked; exits when `tailscaled` does |
| `docker-compose.yml` | Capability, device, volumes, environment |
| `tests/entrypoint-test.sh` | Stub tests for startup failure and `TERM` handling |
| `.github/workflows/docker-publish.yml` | Build, smoke test, publish |

Checks that need no root, network or tailnet:

```bash
shellcheck entrypoint.sh
bash tests/entrypoint-test.sh      # CI does not run this one
docker compose config -q
```

## How it ships

The **Build and publish image** workflow runs shellcheck, builds the image and
checks that the tools inside it run. It then pushes to GHCR on:

- a push to `main`
- a `v*` git tag
- a manual run
- a daily schedule (set for 06:00 UTC; GitHub may start it hours later)

Pull requests are built and tested but not pushed. The workflow uses the built-in
`GITHUB_TOKEN`; there are no other secrets.

| Image tag | Meaning |
|---|---|
| `:latest` | Newest build from `main`; a `v*` tag build also moves it |
| `:sha-<short-sha>` | Newest build of that commit |
| `:<tag>` | A `v*` git tag build |

The daily run rebuilds with current Tailscale, GitHub CLI and Claude Code, and
**overwrites `:latest` and the current commit's `:sha-` tag**. To pin or roll back
to an exact build, use the image digest:
`ghcr.io/msfrox/claude-code-tailscale@sha256:<digest>`.

A fork publishes to its own `ghcr.io/<owner>/<repo>`. Change `image:` in
`docker-compose.yml`, and make the package public if hosts should pull it without
a login.

## Updating

- Running container: `docker compose pull && docker compose up -d`.
- Claude Code also updates itself in place. That update is lost when the
  container is recreated, which goes back to the image's version.
- Local builds cache the package layers. To get new versions:
  `docker compose build --pull --no-cache && docker compose up -d`.

## Where to look next

| Doc | Read it when |
|---|---|
| [docs/hosts.md](docs/hosts.md) | You use `docker run`, Portainer or Unraid |
| [docs/remote-control.md](docs/remote-control.md) | You want to drive it from a phone or browser |
| [docs/access.md](docs/access.md) | You want another way in than Tailscale SSH |
