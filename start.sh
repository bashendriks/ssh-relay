#!/bin/sh
# Starts wstunnel as an SSH relay. Refuses to start without a secret or without targets,
# so it can never run as an open proxy.
set -eu

if [ -z "${RELAY_SECRET:-}" ]; then
  echo "ERROR: RELAY_SECRET is not set; refusing to start an unprotected relay" >&2
  exit 1
fi

set --
count=0
old_ifs=$IFS
IFS=,
for t in ${RELAY_TARGETS:-}; do
  t=$(printf '%s' "$t" | tr -d ' \t\r\n')
  [ -n "$t" ] || continue
  set -- "$@" --restrict-to "$t"
  count=$((count + 1))
done
IFS=$old_ifs

if [ "$count" -eq 0 ]; then
  echo "ERROR: RELAY_TARGETS has no targets (expected host:port,host:port); refusing to start" >&2
  exit 1
fi

echo "ssh-relay: starting with $count allowed target(s) on port ${PORT:-5000}"
# WARN: at INFO, wstunnel logs the matched secret and the target on every connection
exec wstunnel server --log-lvl WARN --restrict-http-upgrade-path-prefix "$RELAY_SECRET" "$@" "ws://0.0.0.0:${PORT:-5000}"
