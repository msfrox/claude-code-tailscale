---
title: Remote Control
description: Drive the container from claude.ai/code or the Claude mobile app.
status: reference
date: 2026-12-25
---

# Remote Control

[Remote Control](https://code.claude.com/docs/en/remote-control) shows this
container as a session at [claude.ai/code](https://claude.ai/code) and in the
Claude mobile app. Claude keeps running in the container, over outbound HTTPS.

It needs a claude.ai subscription login (API keys and `setup-token` tokens do not
work) and a direct connection to `api.anthropic.com`. On Team and Enterprise an
Owner must enable it first.

1. SSH in as `node`, run `claude`, then `/login`. The login persists in
   `/home/node`.
2. Set `RC_ENABLE=1` and recreate the container (`docker compose up -d`).
3. Pick the session by name at claude.ai/code or in the app's **Code** tab.

- The server restarts 15 seconds after it exits (it exits after about 10 minutes
  without network). Its log is `/home/node/remote-control.log`.
- At boot the entrypoint marks `RC_DIR` as trusted in `/home/node/.claude.json`,
  because the server has no terminal to ask on. This needs that file to exist, so
  log in first.
- The app labels the machine with the container's hostname. Set it at creation
  (`hostname:` in Compose, `--hostname` in `docker run`), or you see a random ID.
