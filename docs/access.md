---
title: Other ways into the container
description: Options besides Tailscale SSH, with their trade-offs.
status: reference
date: 2026-12-25
---

# Other ways into the container

By default the container is its own tailnet node and you use
`ssh node@claude-code`, with no SSH keys to manage. The options below are
outlines. The image does not set them up, and they are not tested.

## A. The host's Tailscale, then docker exec

Use this if the host already runs Tailscale and you do not want a second node.

```bash
ssh your-docker-host
docker exec -it claude-code bash
claude
```

- For: one tailnet identity, nothing to authenticate per container.
- Against: two hops, which is slower from a phone. The host needs SSH.
- The entrypoint always starts Tailscale, so to remove it you must change the
  image and entrypoint.

## B. A real SSH server on a published port

Add `openssh-server` to the image, run `sshd`, and publish it on one address only:

```yaml
ports:
  - "100.x.y.z:2222:22"     # the host's tailnet IP, never 0.0.0.0
```

Then `ssh -p 2222 node@100.x.y.z`.

- For: the container need not be a tailnet node.
- Against: you manage host keys and `authorized_keys`. Binding to `0.0.0.0`
  exposes SSH to your whole network.

## C. Cloudflare Tunnel as a backup path

Tailscale SSH answers only on the tailnet, so a tunnel needs a real `sshd` as in
option B. For a path that does not depend on Tailscale, publish that port on
`127.0.0.1`, run `cloudflared` on the host and point it there.

- Put **Cloudflare Access** in front, with a policy for who may connect. Do not
  publish SSH to the internet without it.
- Access can offer a terminal in the browser, so a phone needs no client.
- Against: more setup.

Keep Tailscale SSH as the main way in and add this beside it if you want a second.
