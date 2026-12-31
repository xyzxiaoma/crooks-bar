import { monitorEventLoopDelay, performance } from "node:perf_hooks";
import { WebSocket } from "ws";
import { buildApp } from "./app.js";

/**
 * High-concurrency load & stability benchmark for Crook's Bar multiplayer server.
 *
 * Simulates:
 *  - Concurrent account registration + login bursts (verifies async scrypt does not stall event loop)
 *  - N concurrent 4-player rooms (4*N simultaneous WebSockets)
 *  - Sustained 33.3 Hz binary voice frames (484B) + 15 Hz binary head-look frames (10B) + JSON state sync
 *  - Measures event-loop lag (p50/p95/max), frame delivery rate, latency, and RSS memory.
 *
 * Usage:
 *   npm run stress
 *   STRESS_ROOMS=30 STRESS_DURATION_MS=5000 npm run stress
 */

const ROOM_COUNT = Number(process.env.STRESS_ROOMS ?? 25);
const PLAYERS_PER_ROOM = 4;
const DURATION_MS = Number(process.env.STRESS_DURATION_MS ?? 4000);
const VOICE_INTERVAL_MS = 30; // 33.3 Hz per active speaker
const LOOK_INTERVAL_MS = 66;  // 15 Hz per player
const JSON_INTERVAL_MS = 250; // 4 Hz host state sync

interface RoomClient {
  ws: WebSocket;
  userId: string;
  role: "host" | "client";
  roomIdx: number;
  seatIdx: number;
}

function makeVoiceFrame(seatIdx: number): Buffer {
  const buf = Buffer.alloc(4 + 480);
  buf[0] = 0x01;
  buf[1] = seatIdx;
  buf.writeUInt16LE(18000, 2);
  buf.fill(0x7f, 4);
  return buf;
}

function makeLookFrame(seatIdx: number): Buffer {
  const buf = Buffer.alloc(10);
  buf[0] = 0x02;
  buf[1] = seatIdx;
  buf.writeFloatLE(0.25, 2);
  buf.writeFloatLE(-0.08, 6);
  return buf;
}

function openWs(url: string): Promise<WebSocket> {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    ws.once("open", () => resolve(ws));
    ws.once("error", reject);
  });
}

async function main(): Promise<void> {
  const totalPeers = ROOM_COUNT * PLAYERS_PER_ROOM;
  console.log(
    `[stress] Starting Crook's Bar benchmark: ${ROOM_COUNT} rooms x ${PLAYERS_PER_ROOM} peers = ${totalPeers} WS connections for ${DURATION_MS}ms`,
  );

  const elMonitor = monitorEventLoopDelay({ resolution: 10 });
  elMonitor.enable();

  const bundle = await buildApp({
    logger: false,
    storage: { dbPath: ":memory:" },
    rooms: { maxRooms: Math.max(200, ROOM_COUNT + 20), maxHostedRoomsPerUser: 5 },
    ws: { maxConnections: Math.max(1000, totalPeers + 50), maxConnectionsPerIp: Math.max(500, totalPeers + 50) },
    rateLimit: { enabled: false },
  });

  const baseUrl = await bundle.app.listen({ port: 0, host: "127.0.0.1" });
  const wsBase = baseUrl.replace("http://", "ws://");

  // Phase 1: Concurrent account registration burst (tests async scrypt under load)
  const regStart = performance.now();
  const users: Array<{ token: string; userId: string }> = [];
  const regBatch = 20;
  for (let offset = 0; offset < totalPeers; offset += regBatch) {
    const chunk = Array.from(
      { length: Math.min(regBatch, totalPeers - offset) },
      async (_, i) => {
        const idx = offset + i;
        const res = await fetch(`${baseUrl}/api/auth/register`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            username: `stress_u_${idx}`,
            password: "password123",
            nickname: `玩家${idx}`,
          }),
        });
        if (!res.ok) {
          throw new Error(`Register failed for idx=${idx}: HTTP ${res.status}`);
        }
        const data = (await res.json()) as { token: string; user: { id: string } };
        return { token: data.token, userId: data.user.id };
      },
    );
    users.push(...(await Promise.all(chunk)));
  }
  const regMs = performance.now() - regStart;
  console.log(
    `[stress] Registered ${users.length} users in ${regMs.toFixed(0)}ms (${((users.length / regMs) * 1000).toFixed(1)} req/s)`,
  );

  // Phase 2: Create rooms & connect all 4 peers per room
  const clients: RoomClient[] = [];
  let rxBinaryFrames = 0;
  let rxJsonFrames = 0;
  let txVoiceFrames = 0;
  let txLookFrames = 0;
  let txJsonFrames = 0;
  let wsErrors = 0;

  const connectStart = performance.now();
  await Promise.all(
    Array.from({ length: ROOM_COUNT }, async (_, roomIdx) => {
      const hostUser = users[roomIdx * PLAYERS_PER_ROOM];
      const createRes = await fetch(`${baseUrl}/api/rooms`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${hostUser.token}`,
        },
        body: JSON.stringify({
          name: `StressRoom-${roomIdx}`,
          is_public: true,
          preset: "standard",
        }),
      });
      if (!createRes.ok) {
        throw new Error(`Create room ${roomIdx} failed: HTTP ${createRes.status}`);
      }
      const created = (await createRes.json()) as {
        room: { code: string };
        ws_url: string;
      };
      const code = created.room.code;

      const hostWs = await openWs(`${wsBase}${created.ws_url}`);
      const hostClient: RoomClient = {
        ws: hostWs,
        userId: hostUser.userId,
        role: "host",
        roomIdx,
        seatIdx: 0,
      };
      clients.push(hostClient);

      const seatUserIds = [hostUser.userId, "", "", ""];

      for (let s = 1; s < PLAYERS_PER_ROOM; s += 1) {
        const peerUser = users[roomIdx * PLAYERS_PER_ROOM + s];
        seatUserIds[s] = peerUser.userId;
        const joinRes = await fetch(`${baseUrl}/api/rooms/${code}/join`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${peerUser.token}`,
          },
          body: JSON.stringify({}),
        });
        if (!joinRes.ok) {
          throw new Error(`Join room ${code} seat ${s} failed: HTTP ${joinRes.status}`);
        }
        const joined = (await joinRes.json()) as { ws_url: string };
        const peerWs = await openWs(`${wsBase}${joined.ws_url}`);
        clients.push({
          ws: peerWs,
          userId: peerUser.userId,
          role: "client",
          roomIdx,
          seatIdx: s,
        });
      }

      // Bind seat mapping on host so server validates voice seat indices
      hostWs.send(
        JSON.stringify({
          t: "room.meta_update",
          p: {
            status: "playing",
            player_count: PLAYERS_PER_ROOM,
            alive_mask: 0x0f,
            seat_user_ids: seatUserIds,
          },
        }),
      );
    }),
  );

  for (const c of clients) {
    c.ws.on("message", (_data, isBinary) => {
      if (isBinary) rxBinaryFrames += 1;
      else rxJsonFrames += 1;
    });
    c.ws.on("error", () => {
      wsErrors += 1;
    });
  }

  const connectMs = performance.now() - connectStart;
  console.log(
    `[stress] Connected ${clients.length} WS peers across ${ROOM_COUNT} rooms in ${connectMs.toFixed(0)}ms`,
  );

  // Reset event loop stats right before sustained traffic phase
  elMonitor.reset();

  // Phase 3: Sustained voice + look + JSON sync + concurrent login burst
  const voiceFrameBySeat = [0, 1, 2, 3].map(makeVoiceFrame);
  const lookFrameBySeat = [0, 1, 2, 3].map(makeLookFrame);

  // 1 active speaker per room continuously (33 Hz) + all peers sending head-look (15 Hz) + host JSON (4 Hz)
  const voiceTimer = setInterval(() => {
    for (const c of clients) {
      if (c.seatIdx === 0 && c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(voiceFrameBySeat[0], { binary: true });
        txVoiceFrames += 1;
      }
    }
  }, VOICE_INTERVAL_MS);

  const lookTimer = setInterval(() => {
    for (const c of clients) {
      if (c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(lookFrameBySeat[c.seatIdx], { binary: true });
        txLookFrames += 1;
      }
    }
  }, LOOK_INTERVAL_MS);

  const jsonTimer = setInterval(() => {
    const statePayload = JSON.stringify({
      t: "match.state",
      to: "all",
      p: { night: 2, round: 3, phase: "BUYER_DECISION", pot: 850 },
    });
    for (const c of clients) {
      if (c.role === "host" && c.ws.readyState === WebSocket.OPEN) {
        c.ws.send(statePayload);
        txJsonFrames += 1;
      }
    }
  }, JSON_INTERVAL_MS);

  // Fire a concurrent login storm mid-match to prove async scrypt doesn't stall real-time traffic!
  const midStormPromise = (async () => {
    await new Promise((r) => setTimeout(r, Math.floor(DURATION_MS * 0.35)));
    const stormStart = performance.now();
    await Promise.all(
      Array.from({ length: 20 }, (_, i) =>
        fetch(`${baseUrl}/api/auth/login`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            username: `stress_u_${i}`,
            password: "password123",
          }),
        }).then((r) => {
          if (!r.ok) throw new Error(`Mid-match login failed: HTTP ${r.status}`);
        }),
      ),
    );
    return performance.now() - stormStart;
  })();

  await new Promise((r) => setTimeout(r, DURATION_MS));
  const loginStormMs = await midStormPromise;

  clearInterval(voiceTimer);
  clearInterval(lookTimer);
  clearInterval(jsonTimer);

  // Allow in-flight frames to flush
  await new Promise((r) => setTimeout(r, 200));

  const healthRes = await fetch(`${baseUrl}/healthz`);
  const health = (await healthRes.json()) as Record<string, unknown>;

  const memMb = process.memoryUsage().rss / (1024 * 1024);
  const elP50Ms = elMonitor.percentile(50) / 1e6;
  const elP95Ms = elMonitor.percentile(95) / 1e6;
  const elMaxMs = elMonitor.max / 1e6;

  elMonitor.disable();

  for (const c of clients) {
    try {
      c.ws.close();
    } catch {
      // ignore
    }
  }
  await bundle.app.close();

  const expectedBinaryFanout = (txVoiceFrames + txLookFrames) * (PLAYERS_PER_ROOM - 1);
  const deliveryRatio =
    expectedBinaryFanout > 0 ? (rxBinaryFrames / expectedBinaryFanout) * 100 : 100;

  console.log("\n=== Crook's Bar Concurrency Benchmark Report ===");
  console.log(`Rooms / Peers:       ${ROOM_COUNT} rooms / ${totalPeers} WS peers`);
  console.log(`Health snapshot:     active_rooms=${health.active_rooms}, ws_connections=${health.ws_connections}`);
  console.log(`Mid-match 20 logins: ${loginStormMs.toFixed(1)} ms`);
  console.log(`Sent frames:         voice=${txVoiceFrames}, look=${txLookFrames}, json=${txJsonFrames}`);
  console.log(`Received fan-out:    binary=${rxBinaryFrames} (${deliveryRatio.toFixed(1)}% of ${expectedBinaryFanout}), json=${rxJsonFrames}`);
  console.log(`Event-loop lag:      p50=${elP50Ms.toFixed(2)}ms, p95=${elP95Ms.toFixed(2)}ms, max=${elMaxMs.toFixed(2)}ms`);
  console.log(`Process RSS memory:  ${memMb.toFixed(1)} MB`);
  console.log(`WS errors:           ${wsErrors}`);

  if (wsErrors > 0 || deliveryRatio < 95.0 || elP95Ms > 100.0) {
    console.error("[stress] FAIL: threshold exceeded");
    process.exit(1);
  }
  console.log("[stress] PASS: server handled high concurrency smoothly.");
}

main().catch((err) => {
  console.error("[stress] Fatal error:", err);
  process.exit(1);
});
