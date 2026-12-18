#!/bin/sh
# Local tests for the relay. Run from Git Bash or any POSIX shell with Docker: sh test/relay-test.sh
set -eu
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1

KEY_DIR="$(mktemp -d)"
# On Git Bash, hand Docker a Windows path (C:/...), not an MSYS one (/tmp/...)
KEY_DIR="$(cd "$KEY_DIR" && (pwd -W 2>/dev/null || pwd))"
export KEY_DIR
ssh-keygen -q -t ed25519 -N '' -f "$KEY_DIR/id_ed25519"
chmod 644 "$KEY_DIR/id_ed25519"   # read by root in the client; copied with 600 before use

DC="docker compose -f docker-compose.test.yml"
cleanup() { $DC down -v --remove-orphans >/dev/null 2>&1 || true; rm -rf "$KEY_DIR"; }
trap cleanup EXIT

$DC build relay
$DC up -d --build --wait sshd othersshd relay client
sleep 3   # sshd needs a moment after the container is up

FAILED=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; FAILED=1; }

# ssh from the client container through the relay; $1 = path prefix (secret), $2 = host
via_relay() {
  $DC exec -T client sh -c "cp /keys/id_ed25519 /tmp/k && chmod 600 /tmp/k && \
    timeout 20 ssh -i /tmp/k -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o ProxyCommand='wstunnel client --log-lvl=off --http-upgrade-path-prefix $1 -L stdio://%h:%p ws://relay:5000' \
      -p 2222 test@$2 echo hello" 2>/dev/null
}

out="$(via_relay test-secret sshd || true)"
[ "$out" = "hello" ] && pass tunnel_ok || fail "tunnel_ok (got '$out')"

# The relay is internet-facing and its logs may end up in a shared log store: no secret, no target names
logs="$($DC logs relay 2>&1)"
if printf '%s' "$logs" | grep -q -e test-secret -e 'sshd:2222'; then
  fail "secret_and_targets_not_logged (found in relay logs)"; else pass secret_and_targets_not_logged; fi

if via_relay nope sshd >/dev/null; then fail wrong_secret_refused; else pass wrong_secret_refused; fi

if via_relay test-secret othersshd >/dev/null; then fail unlisted_target_refused; else pass unlisted_target_refused; fi

# Start-up checks: the relay must exit, not serve, when misconfigured
startup() {  # $1 = env assignment; prints output, returns exit code
  timeout 10 $DC run --rm --no-deps -e "$1" relay 2>&1
}
if out="$(startup RELAY_SECRET=)"; then fail "missing_secret_refuses_start (exit 0)";
elif echo "$out" | grep -q RELAY_SECRET; then pass missing_secret_refuses_start;
else fail "missing_secret_refuses_start (no message: $out)"; fi

if out="$(startup 'RELAY_TARGETS= , ')"; then fail "no_targets_refuses_start (exit 0)";
elif echo "$out" | grep -q RELAY_TARGETS; then pass no_targets_refuses_start;
else fail "no_targets_refuses_start (no message: $out)"; fi

exit $FAILED
