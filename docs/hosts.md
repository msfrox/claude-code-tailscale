---
title: Other ways to run the container
description: docker run, a Portainer Git stack and an Unraid template.
status: reference
date: 2026-12-25
---

# Other ways to run the container

The main path is Docker Compose, in the [README](../README.md). None of the
recipes below was run on 25 Dec 2026.

## Plain docker build and run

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

## Portainer Git stack

1. **Stacks, Add stack**, name it `claude-code`.
2. Build method: **Repository**.
3. Repository URL: `https://github.com/msfrox/claude-code-tailscale`
4. Repository reference: `refs/heads/main`
5. Compose path: `docker-compose.yml`
6. Authentication: off for a public repo. A private fork needs a fine-grained
   token with *Contents: Read-only*.
7. Environment variables: see the README's settings table. `TS_AUTHKEY` is enough
   for an unattended first join.
8. **Deploy the stack.**

The compose file has both `image:` and `build:`, so check whether your stack
pulled the published image or built its own.

## Unraid

This worked when last used but is no longer tested by the author.

1. **Docker** tab, **Add Container**. Name: `claude-code`.
2. Repository: `ghcr.io/msfrox/claude-code-tailscale:latest`
3. In **Advanced view**, set Extra Parameters to
   `--cap-add NET_ADMIN --hostname claude-code`. Without `--hostname` the machine
   shows as a random container ID, and you cannot rename a running container.
4. Add a Device: `/dev/net/tun`
5. Add these paths:

   | Container path | Host path (example) |
   |---|---|
   | `/var/lib/tailscale` | `/mnt/user/appdata/claude-code/tailscale` |
   | `/home/node` | `/mnt/user/appdata/claude-code/home` |
   | `/workspace` | your projects folder |

6. Add variables `TS_HOSTNAME`, `TS_AUTHKEY` (first join only) and, if wanted,
   `RC_ENABLE`.
7. **Apply**, then watch the log for the join or the login URL.

No published ports are needed; the network type can stay **bridge**. To update,
use **Force update** on the container.

The image carries a label that makes the Unraid console open `bash`, so the
console also lands as `node`.
