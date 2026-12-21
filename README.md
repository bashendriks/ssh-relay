# ssh-relay

Carries SSH over HTTPS. A [wstunnel](https://github.com/erebe/wstunnel) server that forwards
WebSocket connections to a fixed list of SSH servers. Use it from a network that only lets HTTPS out.

```
laptop: ssh ──ProxyCommand──> wstunnel client ══ wss:// ══> your host: TLS proxy ──> ssh-relay ──tcp──> vps:22
```

SSH runs end to end through the tunnel: the relay only sees encrypted SSH traffic, never keys or passwords.

## Safety

- **No secrets in this repo.** It is public. The secret and the target list are set only in the environment
  of the host that runs the relay (an `.env` next to `docker-compose.yml`, never committed).
- The relay **refuses to start** without `RELAY_SECRET` or without at least one target, so it never runs as an
  open proxy.
- A client must send the secret as its HTTP upgrade path prefix; other requests are refused.
- Only the `host:port` entries in `RELAY_TARGETS` are reachable.

## Configuration

| Variable | Meaning |
|---|---|
| `RELAY_SECRET` | Shared secret. Generate with `openssl rand -hex 32`. |
| `RELAY_TARGETS` | Comma-separated `host:port` list, e.g. `203.0.113.10:22,vps2.example.com:22`. |
| `PORT` | Listen port, default `5000` (published on `127.0.0.1` only). |

Each target must be written **exactly** as the client's ssh `HostName` (an IP stays an IP, a DNS name stays a
name), because the relay compares the requested destination with this list.

## Deploy on a host you control

Run it on a server of your own, such as a small VPS with Docker and a DNS name. **Do not deploy it to a PaaS.**
Platforms tend to treat a tunnel as abuse, whatever its allowlist: Lyngbak (formerly Miget) suspended the
whole workspace minutes after this relay started there (2026-12-18).

```bash
git clone https://github.com/bashendriks/ssh-relay.git && cd ssh-relay
printf 'RELAY_SECRET=%s\nRELAY_TARGETS=203.0.113.10:22\n' "$(openssl rand -hex 32)" > .env
docker compose up -d --build
```

The relay listens on plain `ws://127.0.0.1:5000`. Put a TLS reverse proxy in front of it, which also passes
WebSockets, e.g. [Caddy](https://caddyserver.com) with automatic HTTPS:

```
relay.example.com {
	reverse_proxy 127.0.0.1:5000
}
```

Do not add Basic Auth: the secret is the protection, and the wstunnel client would otherwise need
credentials too. The secret travels in the request path, so it can show up in the reverse proxy's access
logs; turn those off for this site, or rotate the secret (new value in `.env`, `docker compose up -d`, and
the same value on every client) when logs may have leaked.

### Example: Synology NAS with Portainer, behind a home router

`deploy/synology/` has two Portainer stacks: `proxy-stack.yml` (Caddy, the only container with a port) and
`relay-stack.yml` (the relay, no port, reachable only over the docker network `proxy`). More containers can
join `proxy` later and get their own site in the Caddyfile.

1. DNS: a CNAME `relay.example.com` → your router's DDNS name (e.g. `xxx.asuscomm.com`).
2. Router(s): forward TCP 443 → NAS:8443 and nothing else; with two routers in a row, forward on both. Port 80
   stays closed: Caddy gets its certificate over 443 (TLS-ALPN). Turn off UPnP and web access from WAN.
3. On the NAS, copy `Caddyfile.example` to `/volume1/docker/caddy/Caddyfile`.
4. Portainer → Stacks → `proxy` from `proxy-stack.yml`, with variables `RELAY_DOMAIN` and `RELAY_SECRET`.
5. Portainer → Stacks → `ssh-relay`: paste `relay-stack.yml` into the web editor (the image is built from GitHub),
   with variables `RELAY_SECRET` (the same) and `RELAY_TARGETS`.
6. Test from outside your network (e.g. a phone on mobile data): `https://relay.example.com/` must drop the
   connection, and DSM and Portainer must not answer from outside at all.

Never forward DSM (5000/5001) or Portainer (9000/9443) ports; reach those over the router's VPN instead.

## Client

```
Host myvps
  HostName 203.0.113.10
  User deploy
  ProxyCommand wstunnel client --log-lvl=off --http-upgrade-path-prefix <secret> -L stdio://%h:%p wss://relay.example.com
```

## Test locally

```bash
sh test/relay-test.sh
```

Starts the relay, an allowed and a not-allowed SSH server and a client in Docker, and checks: SSH through the
relay works; a wrong secret and an unlisted target are refused; the relay will not start without a secret or
without targets.
