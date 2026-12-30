# Crook's Bar Multiplayer Server (`@crooks-bar/server`)

Self-hosted control plane and WebSocket relay server for **《奸商酒馆 · Crook's Bar》**.

- **Zero native build dependencies**: uses Node 22 built-in `node:sqlite` (`DatabaseSync`) with automatic atomic JSON-file fallback on older Node runtimes.
- **Account + Password Authentication**: salted `crypto.scryptSync` password hashing (`timingSafeEqual`) + 30-day revocable Bearer session tokens.
- **Room Directory & 6-Char Room Codes**: unambiguous Base32 codes (`ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, excluding `0/O/1/I`), public/private toggle, password protection, protocol version checks, and mid-match reconnect tokens.
- **Low-Latency WebSocket Relay**:
  - Text JSON envelope routing with authoritative `from` rewriting and host/client permission enforcement.
  - Direct server fan-out for binary voice (`0x01`, with dead-spectator voice isolation & backpressure drop) and head-look (`0x02`) frames.

## Quick Start (Monorepo)

```bash
# Install workspace dependencies
npm install

# Run in watch mode (default http://0.0.0.0:8080)
npm run dev:server

# Build production JS into apps/server/dist
npm run build:server

# Run Vitest test suite
npm run test:server
```

## Docker Deployment

```bash
cd apps/server
docker compose up -d --build
```

Verify health:

```bash
curl http://127.0.0.1:8080/healthz
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `HOST` | `0.0.0.0` | Listen address |
| `PORT` | `8080` | HTTP & WebSocket port |
| `DB_PATH` | `./data/crooks-bar.sqlite` | Persistent database path |
| `LOG_LEVEL` | `info` | Fastify log level (`debug`, `info`, `warn`, `error`) |

## API Summary

### REST Endpoints

- `GET /healthz` — Server status (`ok`, `version`, `online_users`, `active_rooms`)
- `POST /api/auth/register` — Register account (`username`, `password`, optional `nickname`)
- `POST /api/auth/login` — Sign in (`username`, `password`)
- `GET /api/auth/me` — Fetch profile & `server_stats` (Bearer)
- `PATCH /api/auth/me` — Update `nickname` / `preferred_char_id` (Bearer)
- `POST /api/auth/logout` — Revoke session token (Bearer)
- `POST /api/rooms` — Create room & get 6-char code + WS ticket (Bearer)
- `GET /api/rooms` — Browse public rooms (`status`, `preset`, `q`, `limit`) (Bearer)
- `POST /api/rooms/:code/join` — Join room by code (case/dash insensitive) (Bearer)
- `DELETE /api/rooms/:code` — Close room (Host only, Bearer)

### WebSocket Relay (`/ws/rooms/:code?token=<room_token>`)

- **System events**: `sys.welcome`, `sys.peer_joined`, `sys.peer_left`, `sys.host_disconnected`, `sys.ping` / `sys.pong`, `room.meta_update` (host only)
- **JSON relay**: `{ t, to, from, seq, p }` — server always sets `from = authenticated_user_id`; clients may only send `to: "host"`; host may send `to: "all"` (all clients) or `to: "<user_id>"`.
- **Binary frames**:
  - `0x01` Voice: `[0x01][seat_u8][rms_u16_le][mulaw <= 480B]` — overwrites `seat_u8` from `seat_user_ids`, enforces `spectator_voice_isolation` + `alive_mask`, drops if recipient `bufferedAmount > 4096`.
  - `0x02` Head look: `[0x02][seat_u8][yaw_f32_le][pitch_f32_le]` (10 bytes) — overwrites `seat_u8`, drops if recipient `bufferedAmount > 2048`.
