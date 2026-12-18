# ssh-relay

Carries SSH over HTTPS. A [wstunnel](https://github.com/erebe/wstunnel) server that runs on Lyngbak and forwards
WebSocket connections to a fixed list of SSH servers. Use it from a network that only lets HTTPS out.

```
laptop: ssh ──ProxyCommand──> wstunnel client ══ wss:// ══> Lyngbak: ssh-relay ──tcp──> vps:22
```

SSH runs end to end through the tunnel: the relay only sees encrypted SSH traffic, never keys or passwords.

## Safety

- **No secrets in this repo.** Lyngbak's free tier builds from a public Git repo, so everything here is public.
  The secret and the target list are Lyngbak environment variables only.
- The relay **refuses to start** without `RELAY_SECRET` or without at least one target, so it never runs as an
  open proxy.
- A client must send the secret as its HTTP upgrade path prefix; other requests are refused.
- Only the `host:port` entries in `RELAY_TARGETS` are reachable.

## Configuration

| Variable | Meaning |
|---|---|
| `RELAY_SECRET` | Shared secret. Generate with `openssl rand -hex 32`. |
| `RELAY_TARGETS` | Comma-separated `host:port` list, e.g. `203.0.113.10:22,vps2.example.com:22`. |
| `PORT` | Listen port, default `5000` (the port Lyngbak's ingress reaches). |

Each target must be written **exactly** as the client's ssh `HostName` (an IP stays an IP, a DNS name stays a
name), because the relay compares the requested destination with this list.

## Deploy on Lyngbak

Create an app from this public Git repo (as for ttyd-ssh). Lyngbak builds the `Dockerfile`, uses
`docker-compose.yml` + `compose.miget.yaml`, and exposes port 5000 over HTTPS. Set `RELAY_SECRET` and
`RELAY_TARGETS` as environment variables. Do not enable Basic Auth: the secret is the protection, and the
wstunnel client would otherwise need credentials too.

## Client

```
Host myvps
  HostName 203.0.113.10
  User deploy
  ProxyCommand wstunnel client --log-lvl=off --http-upgrade-path-prefix <secret> -L stdio://%h:%p wss://<app>.eu-east-1.migetapp.com
```

## Test locally

```bash
sh test/relay-test.sh
```

Starts the relay, an allowed and a not-allowed SSH server and a client in Docker, and checks: SSH through the
relay works; a wrong secret and an unlisted target are refused; the relay will not start without a secret or
without targets.
