# Claude Code + Tailscale container

A headless [Claude Code](https://claude.com/claude-code) CLI you reach over your
tailnet via Tailscale SSH. This is the "baked image" version of the container
that was previously hand-patched at runtime — building it means Node, npm,
system packages, and the `/usr/local` write-permission fix all survive container
recreation, host reboots, and image re-pulls.

## What's inside

| Component     | Version / notes                                        |
|---------------|--------------------------------------------------------|
| Base image    | `node:24-bookworm` (Node 24 LTS, npm, yarn, corepack)  |
| Tailscale     | latest stable from pkgs.tailscale.com                  |
| GitHub CLI    | latest stable from cli.github.com                      |
| Claude Code   | `@anthropic-ai/claude-code@latest`, self-update works  |
| User          | runs as `root` (for tailscaled); SSH logs you in `node`|

## Why this exists

The original container ran Node 20 and had `/usr/local` owned by root, so
`claude` couldn't self-update ("no write permission to npm prefix"). Those fixes
were applied live, inside the running container's throwaway overlay layer, and
would be lost on any recreate. This image bakes them in permanently.

## Files

- `Dockerfile` — the image definition
- `entrypoint.sh` — starts tailscaled + joins the tailnet with SSH enabled
- `docker-compose.yml` — build + run with the right caps, device, and volumes
- `.env.example` — copy to `.env` and fill in for an unattended first join
- `.github/workflows/docker-publish.yml` — builds + pushes the image to GHCR

## The image (GHCR)

A GitHub Actions workflow (`.github/workflows/docker-publish.yml`) builds this
image and publishes it to the GitHub Container Registry. It runs:

- whenever `main` is pushed to,
- on version tags (`v*`),
- on manual dispatch, and
- on a daily schedule (06:00 UTC), so the published image is rebuilt every day.

Each build is published with these tags:

| Tag | Meaning |
| --- | --- |
| `:latest` | the most recent build of the default branch (push, manual run or daily schedule) |
| `:<short-sha>` | the commit the image was built from (e.g. `:c920037`) |
| `:<tag>` | a git tag build, e.g. `:v1.0.0` |

```
ghcr.io/<owner>/claude-code-tailscale:latest
```

To roll back or pin a known-good build, pull a `:<short-sha>` (or version tag)
instead of `:latest`:

```
docker pull ghcr.io/<owner>/claude-code-tailscale:<short-sha>
```

> **One-time:** after the first workflow run, open the repo's **Packages →
> package settings** and set the package visibility to **Public** so hosts
> can `docker pull` it without credentials.

You can either pull that prebuilt image (Options A/B below) or build locally
(Options C/D).

## Deploy

The recommended path is Docker Compose on any Debian (or other Linux) host with
Docker Engine and the Compose plugin. The image is published to GHCR, so the
host pulls it rather than building it.

### Option A — Docker Compose on a Debian host (recommended)

```bash
git clone https://github.com/<owner>/claude-code-tailscale
cd claude-code-tailscale
cp .env.example .env                  # then edit .env (optional TS_AUTHKEY)
docker compose pull                   # fetch ghcr.io/<owner>/claude-code-tailscale:latest
docker compose up -d
docker compose logs -f                # watch it join the tailnet
```

`docker-compose.yml` points at the prebuilt GHCR image
(`ghcr.io/msfrox/claude-code-tailscale:latest`); change the `image:` line if you
publish your own fork. The host needs `/dev/net/tun` available (it is on stock
Debian). If you left `TS_AUTHKEY` blank, the log prints a login URL to authorize
once. After the first join the identity lives in the `/var/lib/tailscale`
volume and the key is no longer needed.

To update, pull a newer image and recreate:
`docker compose pull && docker compose up -d`.

Generate `TS_AUTHKEY` at the Tailscale admin console → **Settings → Keys →
Generate auth key**. It's only needed for the **first** authenticated start.

### Option B — Portainer **Git stack**

Portainer clones the repo, builds from the `Dockerfile`, and runs the stack.

1. **Stacks → Add stack →** name it `claude-code`.
2. Build method: **Repository**.
3. **Repository URL:** `https://github.com/<owner>/claude-code-tailscale`
4. **Repository reference:** `refs/heads/main`
5. **Compose path:** `docker-compose.yml`
6. **Public repo → leave Authentication OFF.** (Only a **private** fork needs a
   token: toggle Authentication ON, username = your GitHub user, password = a
   fine-grained PAT with *Contents: Read-only* on that repo.)
7. **Environment variables:**
   | Name            | Value                                            | Required |
   |-----------------|--------------------------------------------------|----------|
   | `TS_AUTHKEY`    | a Tailscale auth key (see below)                 | first join only |
   | `TS_HOSTNAME`   | `claude-code`                                    | optional |
   | `WORKSPACE_PATH`| host path for projects, e.g. `/srv/projects` | optional |
   | `RC_ENABLE`     | `1` to enable Remote Control (see below)         | optional |
8. **Deploy the stack.**

### Option C — build locally with Compose

```bash
cd /path/to/claude-code-tailscale
cp .env.example .env
docker compose build
docker compose up -d
```

### Option D — plain docker build & run

```bash
docker build -t claude-code-tailscale:latest .
docker run -d --name claude-code --hostname claude-code \
  --restart unless-stopped \
  --cap-add NET_ADMIN --device /dev/net/tun \
  -e TS_HOSTNAME=claude-code \
  -e TS_AUTHKEY=tskey-auth-xxxxx \
  -v tailscale-state:/var/lib/tailscale \
  -v node-home:/home/node \
  -v /path/on/host/projects:/workspace \
  claude-code-tailscale:latest
```

### Unraid (no longer tested by the author)

> This template was written for Unraid and worked when last used, but the
> author now runs the image on Debian with Docker Compose, so these steps are
> not re-tested against current Unraid releases.

Unraid's Docker manager pulls a prebuilt image from a registry, so use the GHCR
image above.

1. **Docker** tab → **Add Container**.
2. **Name:** `claude-code`
3. **Repository:** `ghcr.io/<owner>/claude-code-tailscale:latest`
4. Switch the template to **Advanced view** (toggle, top-right) and set
   **Extra Parameters:** `--cap-add NET_ADMIN --hostname claude-code`
   (the `--hostname` is what names this machine in Tailscale **and** in the
   Remote Control environment list — without it Docker uses the random container
   ID like `8168f4369266`, which can't be renamed on a running container.)
5. **Add** a **Device:** value `/dev/net/tun`
6. **Add** these **Path** mappings (Container path → host path):
   | Container path        | Host path (example)                              |
   |-----------------------|--------------------------------------------------|
   | `/var/lib/tailscale`  | `/mnt/user/appdata/claude-code/tailscale`        |
   | `/home/node`          | `/mnt/user/appdata/claude-code/home`             |
   | `/workspace`          | your projects path, e.g. `/mnt/user/Projects`    |
7. **Add** these **Variables**:
   | Name         | Value                                              |
   |--------------|----------------------------------------------------|
   | `TS_HOSTNAME`| `claude-code`                                      |
   | `TS_AUTHKEY` | a Tailscale auth key (first join only — see below) |
   | `RC_ENABLE`  | `1` to enable Remote Control (optional — see below)|
8. **Apply.** Watch the container log for the tailnet join; if you left
   `TS_AUTHKEY` blank the log prints a login URL to authorize once. After the
   first join the identity lives in the `/var/lib/tailscale` mapping and the key
   is no longer needed.

> No published ports are needed — access is over Tailscale SSH. Network type can
> stay **bridge**; Tailscale runs inside the container via `/dev/net/tun`.
>
> **Updating:** click the container → **Force update** to pull a newer image.
> Because Node/system packages live in the image, that's how you move versions.

## Using host bind mounts instead of named volumes

By default `/home/node` and `/var/lib/tailscale` use named volumes, and
`/workspace` follows `WORKSPACE_PATH`. To pin any of them to specific host paths
(e.g. a dedicated data disk, or to migrate an existing container's data), set
`TAILSCALE_PATH` and/or `HOME_PATH` in `.env` (or the Portainer stack
env):

```
TAILSCALE_PATH=/path/on/host/tailscale
HOME_PATH=/path/on/host/home
WORKSPACE_PATH=/path/on/host/projects
```

Leave either blank to keep using its named volume. If you're building the
`docker run` command by hand (Option D) instead of compose, pass the same host
paths directly as `-v` flags.

**Migrating an existing `/var/lib/tailscale` keeps that node's identity**, so it
stays the same tailnet machine with the same IP and no re-auth. Migrating
`/home/node` keeps your Claude Code login and config.

## Advanced: extra flags

- **`TS_EXTRA_ARGS`** — extra flags appended to `tailscale up`, on top of the
  `--ssh --hostname=$TS_HOSTNAME --accept-dns=false` (and `--authkey`, when
  `TS_AUTHKEY` is set) this image already passes. Useful for e.g.
  `--advertise-routes=10.0.1.0/24` or `--accept-routes`. Unset by default —
  nothing extra is appended.
- **`RC_EXTRA_ARGS`** — extra flags appended to the `claude remote-control`
  command; see [Remote Control](#remote-control-drive-from-your-phone-or-a-browser)
  below for the rest of that setup. Unset by default.

Both are word-split and appended unquoted, same as a normal shell command line —
don't rely on them for values containing spaces.

## Access methods

By default you reach the container **directly over Tailscale SSH**: the
container is its own tailnet node (via its bundled `tailscaled`), and
`tailscale up --ssh` lets you `ssh claude-code` from any device on your tailnet
with no SSH keys to manage — the tailnet identity authenticates you. This is the
slickest option, especially from a phone, and is what this image ships with.

> **One user everywhere.** Tailscale SSH logs you in as `node`, but a host
> console or `docker exec` runs as `root`. To keep a single user (and a
> single `~/.claude` login), the image drops interactive root shells into `node`
> automatically, so `docker exec -it claude-code bash` behaves like SSH. For a genuine root shell
> (maintenance), bypass it with `docker exec -e STAY_ROOT=1 -it claude-code bash`.

If you'd rather **not** run Tailscale inside the container (e.g. your host
already runs Tailscale and you don't want a second tailnet node), here are the
main alternatives and their trade-offs.

### A) Reuse the host's Tailscale — SSH to host, then `docker exec`

No Tailscale and no SSH server inside the container at all. Reach the host over
its existing tailnet, then step in:

```bash
ssh your-docker-host          # over the host's Tailscale
docker exec -it claude-code bash
claude
```

- **Pros:** simplest image (drop `tailscaled`, the `NET_ADMIN` cap, and
  `/dev/net/tun`); one tailnet identity; nothing to authenticate per-container.
- **Cons:** two hops (less slick from a phone); needs host SSH reachable over the
  tailnet.

To use this, you can base the container on a plain `node:24-bookworm` without the
Tailscale bits — or keep this image and just ignore its Tailscale layer.

### B) Real SSH server on a published port (bound to the tailnet)

Add `openssh-server` to the image, run `sshd`, and publish it **bound to the
host's Tailscale IP** so it isn't exposed on your LAN:

```yaml
# docker-compose.yml
ports:
  - "100.x.y.z:2222:22"     # host's tailnet IP ONLY — not 0.0.0.0
```

Then `ssh -p 2222 node@100.x.y.z`. You manage `authorized_keys` yourself.

- **Pros:** direct-ish access without the container being its own tailnet node;
  works as the entry point for a Cloudflare Tunnel (option C).
- **Cons:** you run and secure `sshd` (host keys, `authorized_keys`); **binding
  to `0.0.0.0` by mistake exposes SSH to your whole LAN** — always pin the
  tailnet IP.

### C) Cloudflare Tunnel — a Tailscale-independent backup path

Because Tailscale SSH does not expose a normal TCP port, `cloudflared` cannot
tunnel to it. Give it a real `sshd` port (option B) first, then run `cloudflared`
**on the host** (it runs fine as a container or a system service) pointing at that port,
behind **Cloudflare Access**:

- Create a Zero Trust **Access application** for the SSH hostname and an Access
  policy (who may connect).
- Cloudflare's browser-based terminal lets you reach it **from a phone with no
  client installed** — a genuinely separate path that still works if Tailscale
  is down.
- **Cons:** more setup (Cloudflare Zero Trust + Access); keep it behind Access so
  you're not publishing SSH to the internet.

> **Recommendation:** keep Tailscale SSH (the default) as your primary — it's the
> most convenient. If you want redundancy, add option C **alongside** it (run
> `cloudflared` on the host) rather than removing Tailscale, so you have two
> independent ways in.

## Remote Control (drive from your phone or a browser)

[Remote Control](https://code.claude.com/docs/en/remote-control) makes this
container appear as a **live session** at
[claude.ai/code](https://claude.ai/code) and in the Claude mobile app's **Code**
tab, so you can steer it from your phone or any browser. Claude keeps running
**inside the container** — your files, MCP servers, and tools stay local, and
the connection is **outbound HTTPS only**, so no ports are published.

> This is different from "Claude Code on the web" and the **New cloud
> environment** dialog in the app: those run on Anthropic's cloud and can't
> point at your own machine. Remote Control is how a self-hosted container like
> this one shows up in the apps.

**Requirements:** a claude.ai **Pro/Max/Team/Enterprise** subscription (API keys
and `setup-token` logins are not eligible), and a Claude Code that talks to
`api.anthropic.com` directly (no `ANTHROPIC_BASE_URL` override).

**Enable it:**

1. **Log in once.** SSH into the container as `node`, run `claude`, then
   `/login` and complete the claude.ai sign-in. The login is stored in
   `/home/node`, so it persists across restarts.
2. **Set `RC_ENABLE=1`** on the container (compose/`.env`, Portainer stack env)
   and restart. Optionally set `RC_NAME` (the title shown
   in the app; defaults to `TS_HOSTNAME`), `RC_DIR` (the directory it serves;
   defaults to `/workspace`), and `RC_EXTRA_ARGS` (extra flags appended to the
   `claude remote-control` command — see [Advanced: extra
   flags](#advanced-extra-flags)).
3. **Connect.** Open [claude.ai/code](https://claude.ai/code) or the Claude app's
   **Code** tab and pick the session by name — it shows a computer icon with a
   green dot when online.

The entrypoint runs `claude remote-control` as the `node` user under a small
supervisor loop, so it restarts automatically after the ~10-minute network-idle
timeout or any crash. Its output goes to **`/home/node/remote-control.log`**.

**Naming what you see in the app.** The app shows an *environment* (the machine)
containing *sessions*. The environment is labelled with the container's
**hostname**, so set one (`--hostname claude-code`, or `hostname:` in compose) or
it shows the random container ID. Individual sessions are labelled by `RC_NAME`
(the `--name`), and new sessions you spawn from the app are named from your first
prompt. The hostname can only be set when the container is created, not on a
running container.

> Because Remote Control refuses an untrusted directory and offers no flag to
> accept the trust dialog non-interactively, the entrypoint pre-marks `RC_DIR`
> as trusted in the `node` user's `~/.claude.json` at boot (before any `claude`
> process runs). If you point `RC_DIR` somewhere new, that directory is trusted
> automatically on the next restart.

## Required container settings (don't drop these)

- **Capability `NET_ADMIN`** and **device `/dev/net/tun`** — without them
  tailscaled can't create the `tailscale0` interface and Tailscale (your only
  way in) won't work.
- **Persistent `/var/lib/tailscale`** — without it you re-authenticate on every
  restart.

## Updating

- **Claude Code** self-updates at runtime now (the `/usr/local` fix). No rebuild
  needed for CLI updates.
- **Published image** — rebuilt daily by CI with a date build argument, so each
  morning's `:latest` carries the current Tailscale, GitHub CLI and Claude Code
  releases (not only when the Node base image changes). Pull to pick it up.
- **Node / system packages** — rebuild the image periodically:
  `docker compose build --pull && docker compose up -d`. Because Node lives in
  the image (not a volume), a rebuild is how you move Node versions going
  forward — no more hand-patching.
