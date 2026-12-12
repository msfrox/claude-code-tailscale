#!/bin/bash
# Stub-based tests for entrypoint.sh. No root, no network, no Docker: fake
# `tailscaled` and `tailscale` binaries are put first on PATH.
#   1. tailscaled dies at start  -> entrypoint exits non-zero within 5 s
#   2. SIGTERM while running      -> entrypoint exits within 2 s, tailscaled gone
# Run: bash tests/entrypoint-test.sh
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

fail=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }

# Fake tailscale: `up` succeeds immediately.
cat > "$work/bin/tailscale" <<'STUB'
#!/bin/sh
exit 0
STUB

# Fake tailscaled, mode chosen by STUB_MODE: "die" exits 1 at once without a
# socket; "run" creates the socket path, records its PID, and sleeps.
cat > "$work/bin/tailscaled" <<'STUB'
#!/bin/bash
for a in "$@"; do case "$a" in --socket=*) sock="${a#--socket=}";; esac; done
if [ "${STUB_MODE:-run}" = die ]; then exit 1; fi
echo $$ > "$STUB_PIDFILE"
python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); import time; time.sleep(300)' "$sock" &
trap 'kill $! 2>/dev/null; exit 0' TERM INT
wait
STUB
chmod +x "$work/bin/"*

run_entrypoint() { # $1 = mode; starts entrypoint in background, sets EP_PID
  rm -rf "$work/state" "$work/run"
  PATH="$work/bin:$PATH" STUB_MODE="$1" STUB_PIDFILE="$work/ts.pid" \
    TS_STATE_DIR="$work/state" TS_RUN_DIR="$work/run" RC_ENABLE=0 \
    bash "$here/entrypoint.sh" >"$work/out.$1" 2>&1 &
  EP_PID=$!
}

alive() { kill -0 "$1" 2>/dev/null; }

# --- 1. tailscaled dies at start ------------------------------------------------
run_entrypoint die
for _ in $(seq 1 50); do alive "$EP_PID" || break; sleep 0.1; done
if alive "$EP_PID"; then
  bad "dead tailscaled: entrypoint still running after 5 s"
  kill -KILL "$EP_PID" 2>/dev/null
else
  wait "$EP_PID"; rc=$?
  if [ "$rc" -ne 0 ]; then ok "dead tailscaled: entrypoint exited non-zero ($rc) within 5 s"
  else bad "dead tailscaled: entrypoint exited 0"; fi
fi

# --- 2. SIGTERM stops everything ------------------------------------------------
run_entrypoint run
for _ in $(seq 1 50); do [ -S "$work/run/tailscaled.sock" ] && break; sleep 0.1; done
sleep 0.5   # let the entrypoint reach `wait`
ts_pid="$(cat "$work/ts.pid" 2>/dev/null || true)"
if [ -z "$ts_pid" ] || ! alive "$ts_pid"; then
  bad "running stub: tailscaled stub did not start"
else
  kill -TERM "$EP_PID"
  for _ in $(seq 1 20); do alive "$EP_PID" || break; sleep 0.1; done
  if alive "$EP_PID"; then
    bad "SIGTERM: entrypoint still running 2 s after TERM"
    kill -KILL "$EP_PID" 2>/dev/null
  else
    ok "SIGTERM: entrypoint exited within 2 s"
  fi
  sleep 0.2
  if alive "$ts_pid"; then bad "SIGTERM: tailscaled stub still running"; kill -KILL "$ts_pid"
  else ok "SIGTERM: tailscaled stub is gone"; fi
fi

exit "$fail"
