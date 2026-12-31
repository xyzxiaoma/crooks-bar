# Crook's Bar Multiplayer Server (`@crooks-bar/server`)

Self-hosted control plane, WebSocket relay, and zero-CDN auto-update server for **《奸商酒馆 · Crook's Bar》**.

- **Zero native build dependencies**: uses Node 22 built-in `node:sqlite` (`DatabaseSync` with WAL + `busy_timeout=5000` + `synchronous=NORMAL`) with automatic atomic JSON-file fallback.
- **Non-blocking Async Auth**: salted async `crypto.scrypt` (`timingSafeEqual`) so login/registration spikes never block active game rooms or voice relay, plus 30-day revocable Bearer sessions with automatic expired-session pruning.
- **Production Abuse & Concurrency Guards**:
  - Per-IP sliding/fixed-window rate limiting on Auth, Room Creation, and general API routes (`429 RATE_LIMITED` + `Retry-After`).
  - Global room capacity cap (`MAX_ROOMS`) & per-user hosted room limit (`MAX_HOSTED_ROOMS_PER_USER`).
  - Global & per-IP WebSocket connection caps (`MAX_WS_CONNECTIONS`, `MAX_WS_PER_IP`), WS ticket TTL expiry (60s), text-frame rate limiting, proactive server `ws.ping()` heartbeat, and graceful shutdown notices.
- **Zero-CDN Game Auto-Updates (`/updates/*`)**:
  - Drop `manifest.json` and `.pck` hot-patch files into `apps/server/updates/` to serve fast direct updates straight from your VPS (or point `manifest.json` at Cloudflare R2 / GitHub Releases / itch.io with multi-source `fallback_urls`).

## Quick Start (Monorepo)

```bash
# Install workspace dependencies
npm install

# Run in watch mode (default http://0.0.0.0:8080)
npm run dev:server

# Build production JS into apps/server/dist
npm run build:server

# Run Vitest unit & integration test suite
npm run test:server

# Run high-concurrency load benchmark (25 rooms / 100 WS peers + voice/look/auth storm)
npm --workspace @crooks-bar/server run stress
```

## Production Deployment (Docker + Automatic HTTPS/WSS via Caddy)

Recommended on DMIT (`LAX.AS3.Pro.Pocket` or similar VPS with clean CN2 GIA route):

```bash
cd apps/server
mkdir -p updates

# Point your domain A record (e.g. play.yourdomain.com) to your VPS IP, then start:
DOMAIN=play.yourdomain.com docker compose --profile tls up -d --build
```

Verify health & update endpoint:

```bash
curl https://play.yourdomain.com/healthz
curl https://play.yourdomain.com/updates/manifest.json
```

> If you don't want TLS/Caddy yet (IP-only testing): `docker compose up -d --build` listens directly on `:8080`.

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `HOST` | `0.0.0.0` | Listen address |
| `PORT` | `8080` | HTTP & WebSocket port |
| `DB_PATH` | `./data/crooks-bar.sqlite` | Persistent database path |
| `UPDATES_DIR` | `./updates` | Directory for `manifest.json` & `.pck` patches |
| `LOG_LEVEL` | `info` | Fastify log level (`debug`, `info`, `warn`, `error`) |
| `TRUST_PROXY` | `true` | Honor `X-Forwarded-For` behind Caddy/Nginx |
| `MAX_ROOMS` | `200` | Max concurrent rooms before returning `503 SERVER_FULL` |
| `MAX_HOSTED_ROOMS_PER_USER` | `2` | Max simultaneous rooms hosted per account |
| `MAX_WS_CONNECTIONS` | `1000` | Global concurrent WebSocket connection cap |
| `MAX_WS_PER_IP` | `24` | Per-IP concurrent WebSocket cap |
| `RATE_LIMIT_ENABLED` | `true` | Toggle HTTP IP rate limiting |
| `RATE_LIMIT_AUTH_MAX` | `25` | Max register/login requests per IP per minute |
| `RATE_LIMIT_ROOM_CREATE_MAX` | `20` | Max room creates per IP per minute |
| `RATE_LIMIT_API_MAX` | `240` | Max `/api/*` requests per IP per minute |

## API Summary

### REST & Updates Endpoints

- `GET /healthz` — Server status (`ok`, `version`, `online_users`, `active_rooms`, `max_rooms`, `ws_connections`, `uptime_sec`)
- `GET /updates/manifest.json` — Latest version manifest (`Cache-Control: no-cache, must-revalidate`)
- `GET /updates/:filename` — Versioned `.pck` / `.zip` update file (`Cache-Control: public, max-age=31536000, immutable`)
- `POST /api/auth/register` — Register account (`username`, `password`, optional `nickname`)
- `POST /api/auth/login` — Sign in (`username`, `password`)
- `GET /api/auth/me` — Fetch profile & `server_stats` (Bearer)
- `PATCH /api/auth/me` — Update `nickname` / `preferred_char_id` (Bearer)
- `POST /api/auth/logout` — Revoke session token (Bearer)
- `POST /api/rooms` — Create room & get 6-char code + WS ticket (Bearer)
- `GET /api/rooms` — Browse public rooms (`status`, `preset`, `q`, `limit`) (Bearer)
- `POST /api/rooms/:code/join` — Join room by code (case/dash insensitive) (Bearer)
- `DELETE /api/rooms/:code` — Close room (Host only, Bearer)
