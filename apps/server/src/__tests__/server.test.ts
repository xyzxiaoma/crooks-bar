import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { WebSocket, type RawData } from "ws";
import { buildApp, type ServerBundle } from "../app.js";
import { ROOM_CODE_ALPHABET } from "../rooms.js";
import { createStorage } from "../storage.js";
import type {
  ApiErrorBody,
  PublicUser,
  RelayEnvelope,
  RoomSummary,
} from "../types.js";

async function readJson<T>(res: Response): Promise<T> {
  return (await res.json()) as T;
}

interface TestUser {
  token: string;
  user: PublicUser;
}

class WsClientHelper {
  readonly ws: WebSocket;
  private readonly queue: Array<{ isBinary: boolean; data: Buffer }> = [];
  private readonly waiters: Array<
    (item: { isBinary: boolean; data: Buffer }) => void
  > = [];
  private closed = false;

  private constructor(ws: WebSocket) {
    this.ws = ws;
    ws.on("message", (raw: RawData, isBinary: boolean) => {
      const buf = Buffer.isBuffer(raw)
        ? raw
        : Array.isArray(raw)
          ? Buffer.concat(raw)
          : Buffer.from(raw);
      const item = { isBinary, data: buf };
      const waiter = this.waiters.shift();
      if (waiter) {
        waiter(item);
      } else {
        this.queue.push(item);
      }
    });
    ws.on("close", () => {
      this.closed = true;
    });
  }

  static connect(url: string): Promise<WsClientHelper> {
    return new Promise((resolve, reject) => {
      const ws = new WebSocket(url);
      const helper = new WsClientHelper(ws);
      ws.once("open", () => resolve(helper));
      ws.once("error", (err) => reject(err));
    });
  }

  nextRaw(timeoutMs = 2000): Promise<{ isBinary: boolean; data: Buffer }> {
    const existing = this.queue.shift();
    if (existing) {
      return Promise.resolve(existing);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const idx = this.waiters.indexOf(onItem);
        if (idx >= 0) this.waiters.splice(idx, 1);
        reject(new Error(`Timed out waiting for WS message (${timeoutMs}ms)`));
      }, timeoutMs);
      const onItem = (item: { isBinary: boolean; data: Buffer }) => {
        clearTimeout(timer);
        resolve(item);
      };
      this.waiters.push(onItem);
    });
  }

  async nextJson(timeoutMs = 2000): Promise<RelayEnvelope> {
    const item = await this.nextRaw(timeoutMs);
    expect(item.isBinary).toBe(false);
    return JSON.parse(item.data.toString("utf8")) as RelayEnvelope;
  }

  async nextBinary(timeoutMs = 2000): Promise<Buffer> {
    const item = await this.nextRaw(timeoutMs);
    expect(item.isBinary).toBe(true);
    return item.data;
  }

  async expectNoMessage(waitMs = 120): Promise<void> {
    if (this.queue.length > 0) {
      throw new Error(
        `Expected no message, but queue already has ${this.queue.length} item(s)`,
      );
    }
    await new Promise<void>((resolve, reject) => {
      const onItem = (item: { isBinary: boolean; data: Buffer }) => {
        clearTimeout(timer);
        reject(
          new Error(
            `Expected no message, got ${item.isBinary ? `binary(${item.data.length}B)` : item.data.toString("utf8")}`,
          ),
        );
      };
      const timer = setTimeout(() => {
        const idx = this.waiters.indexOf(onItem);
        if (idx >= 0) this.waiters.splice(idx, 1);
        resolve();
      }, waitMs);
      this.waiters.push(onItem);
    });
  }

  sendJson(msg: RelayEnvelope): void {
    this.ws.send(JSON.stringify(msg));
  }

  sendBinary(buf: Buffer): void {
    this.ws.send(buf, { binary: true });
  }

  waitClose(timeoutMs = 2000): Promise<number> {
    if (this.closed || this.ws.readyState === WebSocket.CLOSED) {
      return Promise.resolve(1000);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(
        () => reject(new Error("Timed out waiting for WS close")),
        timeoutMs,
      );
      this.ws.once("close", (code) => {
        clearTimeout(timer);
        resolve(code);
      });
    });
  }

  async close(): Promise<void> {
    if (this.ws.readyState === WebSocket.CLOSED) return;
    const p = this.waitClose();
    this.ws.close();
    await p;
  }
}

describe("Crook's Bar Multiplayer Server", () => {
  let bundle: ServerBundle | null = null;
  let baseUrl = "";
  let wsBaseUrl = "";

  async function startServer(
    opts: Parameters<typeof buildApp>[0] = {},
  ): Promise<ServerBundle> {
    bundle = await buildApp({
      storage: { dbPath: ":memory:", driver: "auto" },
      rooms: { staleRoomMs: 30_000, pruneIntervalMs: 0 },
      ws: { heartbeatTimeoutMs: 30_000, heartbeatSweepMs: 0 },
      ...opts,
    });
    const addr = await bundle.app.listen({ port: 0, host: "127.0.0.1" });
    baseUrl = addr;
    wsBaseUrl = addr.replace(/^http/, "ws");
    return bundle;
  }

  async function registerUser(
    username: string,
    password = "secret123",
    nickname?: string,
  ): Promise<TestUser> {
    const res = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username, password, nickname }),
    });
    expect(res.status).toBe(201);
    const body = (await res.json()) as {
      token: string;
      expires_at: string;
      user: PublicUser;
    };
    return { token: body.token, user: body.user };
  }

  afterEach(async () => {
    if (bundle) {
      await bundle.app.close();
      bundle = null;
    }
  });

  it("serves /healthz with version and live counts", async () => {
    await startServer();
    const res = await fetch(`${baseUrl}/healthz`);
    expect(res.status).toBe(200);
    const body = await readJson<Record<string, unknown>>(res);
    expect(body).toMatchObject({
      ok: true,
      version: "0.2.0",
      online_users: 0,
      active_rooms: 0,
      max_rooms: 200,
      ws_connections: 0,
    });
    expect(typeof body.uptime_sec).toBe("number");
  });

  it("handles full auth lifecycle: register, validation, duplicate, login, me, patch, logout", async () => {
    await startServer();

    // Validation errors
    const badUser = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "ab", password: "secret123" }),
    });
    expect(badUser.status).toBe(400);
    expect((await readJson<ApiErrorBody>(badUser)).error).toBe("INVALID_INPUT");

    const badChars = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "bad-name!", password: "secret123" }),
    });
    expect(badChars.status).toBe(400);
    expect((await readJson<ApiErrorBody>(badChars)).error).toBe("INVALID_INPUT");

    const badPass = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "shiba_01", password: "123" }),
    });
    expect(badPass.status).toBe(400);
    expect((await readJson<ApiErrorBody>(badPass)).error).toBe("INVALID_INPUT");

    // Register valid user
    const regRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        username: "Shiba_Boss",
        password: "password123",
        nickname: "柴探长",
      }),
    });
    expect(regRes.status).toBe(201);
    const regBody = (await regRes.json()) as {
      token: string;
      expires_at: string;
      user: PublicUser;
    };
    expect(regBody.token).toHaveLength(64);
    expect(Date.parse(regBody.expires_at)).toBeGreaterThan(Date.now());
    expect(regBody.user.username).toBe("Shiba_Boss");
    expect(regBody.user.nickname).toBe("柴探长");
    expect(Number(regBody.user.tag)).toBeGreaterThanOrEqual(1000);
    expect(Number(regBody.user.tag)).toBeLessThanOrEqual(9999);
    expect(regBody.user.preferred_char_id).toBe("deadpan-shiba");

    // Case-insensitive duplicate username -> 409
    const dupRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        username: "shiba_boss",
        password: "anotherPassword",
      }),
    });
    expect(dupRes.status).toBe(409);
    expect(await dupRes.json()).toEqual({
      error: "USERNAME_TAKEN",
      message: "该账号已被注册",
    });

    // Login wrong password -> 401
    const badLogin = await fetch(`${baseUrl}/api/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "shiba_boss", password: "wrong" }),
    });
    expect(badLogin.status).toBe(401);
    expect(await badLogin.json()).toEqual({
      error: "INVALID_CREDENTIALS",
      message: "账号或密码错误",
    });

    // Login valid -> 200
    const loginRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        username: "shiba_boss",
        password: "password123",
      }),
    });
    expect(loginRes.status).toBe(200);
    const loginBody = (await loginRes.json()) as {
      token: string;
      user: PublicUser;
    };
    expect(loginBody.user.id).toBe(regBody.user.id);

    // GET /api/auth/me without token -> 401
    const unauthRes = await fetch(`${baseUrl}/api/auth/me`);
    expect(unauthRes.status).toBe(401);
    expect(await unauthRes.json()).toEqual({
      error: "UNAUTHORIZED",
      message: "登录状态已失效，请重新登录",
    });

    // GET /api/auth/me with token -> 200
    const meRes = await fetch(`${baseUrl}/api/auth/me`, {
      headers: { Authorization: `Bearer ${loginBody.token}` },
    });
    expect(meRes.status).toBe(200);
    const meBody = (await meRes.json()) as {
      user: PublicUser;
      server_stats: { online_users: number; active_rooms: number };
    };
    expect(meBody.user.username).toBe("Shiba_Boss");
    expect(meBody.server_stats.online_users).toBeGreaterThanOrEqual(1);

    // PATCH /api/auth/me -> updates nickname & preferred_char_id
    const patchRes = await fetch(`${baseUrl}/api/auth/me`, {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${loginBody.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        nickname: "狐老板",
        preferred_char_id: "sly-fox",
      }),
    });
    expect(patchRes.status).toBe(200);
    const patchBody = (await patchRes.json()) as { user: PublicUser };
    expect(patchBody.user.nickname).toBe("狐老板");
    expect(patchBody.user.preferred_char_id).toBe("sly-fox");

    // POST /api/auth/logout (with empty JSON body to verify Fastify parser)
    const logoutRes = await fetch(`${baseUrl}/api/auth/logout`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${loginBody.token}`,
        "Content-Type": "application/json",
      },
      body: "",
    });
    expect(logoutRes.status).toBe(200);
    expect(await logoutRes.json()).toEqual({ ok: true });

    // Token revoked -> 401
    const afterLogout = await fetch(`${baseUrl}/api/auth/me`, {
      headers: { Authorization: `Bearer ${loginBody.token}` },
    });
    expect(afterLogout.status).toBe(401);
  });

  it("handles room CRUD, public filtering, password/protocol/full/in-progress errors, and reconnect", async () => {
    await startServer();
    const u1 = await registerUser("host_one", "secret123", "房主一号");
    const u2 = await registerUser("guest_two", "secret123", "牌友二号");
    const u3 = await registerUser("guest_three", "secret123", "牌友三号");
    const u4 = await registerUser("guest_four", "secret123", "牌友四号");
    const u5 = await registerUser("guest_five", "secret123", "牌友五号");

    // Create public room with password & protocol_version
    const createPub = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u1.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        name: "黑桃赌桌",
        is_public: true,
        password: "777",
        preset: "blitz",
        protocol_version: "0.5.0",
      }),
    });
    expect(createPub.status).toBe(201);
    const pubData = (await createPub.json()) as {
      room: RoomSummary;
      ws_url: string;
      room_token: string;
      reconnect_token: string;
    };
    expect(pubData.room.code).toHaveLength(6);
    for (const ch of pubData.room.code) {
      expect(ROOM_CODE_ALPHABET.includes(ch)).toBe(true);
    }
    expect(pubData.room.has_password).toBe(true);
    expect(pubData.room.preset).toBe("blitz");
    expect(pubData.room.player_count).toBe(1);
    expect(pubData.room.max_players).toBe(4);
    expect(pubData.ws_url).toBe(
      `/ws/rooms/${pubData.room.code}?token=${pubData.room_token}`,
    );

    // Create private room -> must NOT appear in GET /api/rooms
    const createPriv = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u1.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        name: "秘密包间",
        is_public: false,
        preset: "chaos",
      }),
    });
    expect(createPriv.status).toBe(201);
    const privData = (await createPriv.json()) as { room: RoomSummary };

    // List rooms -> only public room returned
    const listRes = await fetch(`${baseUrl}/api/rooms?preset=blitz&q=黑桃`, {
      headers: { Authorization: `Bearer ${u2.token}` },
    });
    expect(listRes.status).toBe(200);
    const listBody = (await listRes.json()) as {
      rooms: RoomSummary[];
      stats: { online_users: number; active_rooms: number };
    };
    expect(listBody.rooms).toHaveLength(1);
    expect(listBody.rooms[0].code).toBe(pubData.room.code);
    expect(listBody.stats.active_rooms).toBe(2);

    // Private room hidden even when searching by exact code
    const searchPriv = await fetch(
      `${baseUrl}/api/rooms?q=${privData.room.code}`,
      {
        headers: { Authorization: `Bearer ${u2.token}` },
      },
    );
    expect(((await searchPriv.json()) as { rooms: RoomSummary[] }).rooms).toHaveLength(0);

    // 404 ROOM_NOT_FOUND
    const notFound = await fetch(`${baseUrl}/api/rooms/ZZZZZZ/join`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u2.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({}),
    });
    expect(notFound.status).toBe(404);
    expect((await readJson<ApiErrorBody>(notFound)).error).toBe(
      "ROOM_NOT_FOUND",
    );

    // 409 PROTOCOL_MISMATCH (also verifies lowercase + dash code normalization)
    const dashedCode = `${pubData.room.code.slice(0, 3).toLowerCase()}-${pubData.room.code.slice(3).toLowerCase()}`;
    const protoMismatch = await fetch(
      `${baseUrl}/api/rooms/${dashedCode}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u2.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: "777", protocol_version: "0.4.0" }),
      },
    );
    expect(protoMismatch.status).toBe(409);
    expect((await readJson<ApiErrorBody>(protoMismatch)).error).toBe(
      "PROTOCOL_MISMATCH",
    );

    // 403 WRONG_PASSWORD
    const wrongPass = await fetch(`${baseUrl}/api/rooms/${dashedCode}/join`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u2.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ password: "wrong", protocol_version: "0.5.0" }),
    });
    expect(wrongPass.status).toBe(403);
    expect((await readJson<ApiErrorBody>(wrongPass)).error).toBe(
      "WRONG_PASSWORD",
    );

    // Join u2, u3, u4 -> fills room to 4/4
    const joinU2Res = await fetch(`${baseUrl}/api/rooms/${dashedCode}/join`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u2.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ password: "777", protocol_version: "0.5.0" }),
    });
    expect(joinU2Res.status).toBe(200);
    const joinU2 = (await joinU2Res.json()) as {
      room: RoomSummary;
      reconnect_token: string;
    };
    expect(joinU2.room.player_count).toBe(2);

    for (const guest of [u3, u4]) {
      const r = await fetch(`${baseUrl}/api/rooms/${pubData.room.code}/join`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${guest.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: "777", protocol_version: "0.5.0" }),
      });
      expect(r.status).toBe(200);
    }

    // 5th player -> 409 ROOM_FULL
    const fullRes = await fetch(
      `${baseUrl}/api/rooms/${pubData.room.code}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u5.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: "777", protocol_version: "0.5.0" }),
      },
    );
    expect(fullRes.status).toBe(409);
    expect((await readJson<ApiErrorBody>(fullRes)).error).toBe("ROOM_FULL");

    // Simulate match in progress -> new player rejected with MATCH_IN_PROGRESS, u2 reconnect succeeds!
    const roomRec = bundle!.roomManager.getRoom(pubData.room.code)!;
    bundle!.roomManager.applyMetaUpdate(roomRec, { status: "playing" });

    const midJoin = await fetch(
      `${baseUrl}/api/rooms/${pubData.room.code}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u5.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ password: "777", protocol_version: "0.5.0" }),
      },
    );
    expect(midJoin.status).toBe(409);
    expect((await readJson<ApiErrorBody>(midJoin)).error).toBe(
      "MATCH_IN_PROGRESS",
    );

    const reconnectRes = await fetch(
      `${baseUrl}/api/rooms/${pubData.room.code}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u2.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          protocol_version: "0.5.0",
          reconnect_token: joinU2.reconnect_token,
        }),
      },
    );
    expect(reconnectRes.status).toBe(200);

    // Non-host DELETE -> 403
    const nonHostDel = await fetch(
      `${baseUrl}/api/rooms/${pubData.room.code}`,
      {
        method: "DELETE",
        headers: { Authorization: `Bearer ${u2.token}` },
      },
    );
    expect(nonHostDel.status).toBe(403);

    // Host DELETE -> 200 & room deleted
    const hostDel = await fetch(`${baseUrl}/api/rooms/${pubData.room.code}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${u1.token}` },
    });
    expect(hostDel.status).toBe(200);
    expect(await hostDel.json()).toEqual({ ok: true });
    expect(bundle!.roomManager.getRoom(pubData.room.code)).toBeUndefined();
  });

  it("relays WS JSON frames with strict sender/target enforcement and room lifecycle", async () => {
    await startServer();
    const host = await registerUser("ws_host", "secret123", "房主");
    const c1 = await registerUser("ws_client1", "secret123", "牌客一");
    const c2 = await registerUser("ws_client2", "secret123", "牌客二");

    const createRes = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${host.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "中继测试房" }),
    });
    const created = (await createRes.json()) as {
      room: RoomSummary;
      ws_url: string;
    };

    // Invalid token rejected on upgrade
    await expect(
      WsClientHelper.connect(
        `${wsBaseUrl}/ws/rooms/${created.room.code}?token=invalid`,
      ),
    ).rejects.toThrow();

    // Host connects
    const hostWs = await WsClientHelper.connect(`${wsBaseUrl}${created.ws_url}`);
    const hostWelcome = await hostWs.nextJson();
    expect(hostWelcome.t).toBe("sys.welcome");
    expect(hostWelcome.p?.role).toBe("host");
    expect(hostWelcome.p?.user_id).toBe(host.user.id);

    // Ping / pong
    hostWs.sendJson({ t: "sys.ping" });
    const pong = await hostWs.nextJson();
    expect(pong.t).toBe("sys.pong");
    expect(typeof pong.p?.ts).toBe("number");

    // Client 1 joins & connects
    const join1Res = await fetch(
      `${baseUrl}/api/rooms/${created.room.code}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${c1.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
      },
    );
    const join1 = (await join1Res.json()) as { ws_url: string };
    const c1Ws = await WsClientHelper.connect(`${wsBaseUrl}${join1.ws_url}`);
    const c1Welcome = await c1Ws.nextJson();
    expect(c1Welcome.t).toBe("sys.welcome");
    expect(c1Welcome.p?.role).toBe("client");
    expect((c1Welcome.p?.peers as unknown[]).length).toBe(2);

    const hostSeesC1 = await hostWs.nextJson();
    expect(hostSeesC1).toEqual({
      t: "sys.peer_joined",
      p: {
        user_id: c1.user.id,
        nickname: c1.user.nickname,
        tag: c1.user.tag,
        role: "client",
      },
    });

    // Client 2 joins & connects
    const join2Res = await fetch(
      `${baseUrl}/api/rooms/${created.room.code}/join`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${c2.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
      },
    );
    const join2 = (await join2Res.json()) as { ws_url: string };
    const c2Ws = await WsClientHelper.connect(`${wsBaseUrl}${join2.ws_url}`);
    await c2Ws.nextJson(); // welcome
    await hostWs.nextJson(); // peer_joined c2
    await c1Ws.nextJson(); // peer_joined c2

    // Client 1 sends to host with spoofed `from` -> server MUST overwrite `from`
    c1Ws.sendJson({
      t: "lobby.toggle_ready",
      to: "host",
      from: "spoofed_user",
      seq: 7,
      p: { ready: true },
    });
    const hostGot = await hostWs.nextJson();
    expect(hostGot).toEqual({
      t: "lobby.toggle_ready",
      to: "host",
      from: c1.user.id,
      seq: 7,
      p: { ready: true },
    });

    // Client 1 tries to broadcast to "all" -> rejected, peers receive nothing
    c1Ws.sendJson({ t: "lobby.sync", to: "all", p: { fake: true } });
    const c1ErrAll = await c1Ws.nextJson();
    expect(c1ErrAll.t).toBe("sys.error");
    expect(c1ErrAll.p?.error).toBe("FORBIDDEN_TARGET");
    await c2Ws.expectNoMessage();

    // Client 1 tries to unicast to Client 2 -> rejected
    c1Ws.sendJson({ t: "match.snapshot", to: c2.user.id, p: { fake: true } });
    const c1ErrUni = await c1Ws.nextJson();
    expect(c1ErrUni.t).toBe("sys.error");
    await c2Ws.expectNoMessage();

    // Client 1 tries room.meta_update -> rejected
    c1Ws.sendJson({ t: "room.meta_update", p: { status: "playing" } });
    const c1ErrMeta = await c1Ws.nextJson();
    expect(c1ErrMeta.t).toBe("sys.error");
    expect(bundle!.roomManager.getRoom(created.room.code)!.status).toBe("lobby");

    // Host broadcasts to "all" -> delivered to c1 & c2, NOT echoed back to host
    hostWs.sendJson({ t: "lobby.sync", to: "all", p: { countdown: 3 } });
    const c1Sync = await c1Ws.nextJson();
    const c2Sync = await c2Ws.nextJson();
    expect(c1Sync.from).toBe(host.user.id);
    expect(c1Sync.p).toEqual({ countdown: 3 });
    expect(c2Sync.p).toEqual({ countdown: 3 });
    await hostWs.expectNoMessage();

    // Host unicasts to c2 -> only c2 receives it
    hostWs.sendJson({
      t: "match.snapshot",
      to: c2.user.id,
      p: { hand: ["A", "K"] },
    });
    const c2Snap = await c2Ws.nextJson();
    expect(c2Snap.p).toEqual({ hand: ["A", "K"] });
    await c1Ws.expectNoMessage();

    // Client 2 disconnects -> host & c1 receive sys.peer_left, player_count decrements
    await c2Ws.close();
    const hostPeerLeft = await hostWs.nextJson();
    const c1PeerLeft = await c1Ws.nextJson();
    expect(hostPeerLeft).toEqual({
      t: "sys.peer_left",
      p: { user_id: c2.user.id },
    });
    expect(c1PeerLeft).toEqual({
      t: "sys.peer_left",
      p: { user_id: c2.user.id },
    });
    expect(
      bundle!.roomManager.toRoomSummary(
        bundle!.roomManager.getRoom(created.room.code)!,
      ).player_count,
    ).toBe(2);

    // Host disconnects -> c1 receives sys.host_disconnected, socket closes, room removed
    const c1ClosePromise = c1Ws.waitClose();
    await hostWs.close();
    const c1HostGone = await c1Ws.nextJson();
    expect(c1HostGone).toEqual({
      t: "sys.host_disconnected",
      p: { reason: "房主已离开房间" },
    });
    await c1ClosePromise;
    expect(bundle!.roomManager.getRoom(created.room.code)).toBeUndefined();
  });

  it("fans out binary voice (0x01) with authoritative seat & dead-voice isolation and head look (0x02)", async () => {
    await startServer();
    const u0 = await registerUser("seat0_host", "secret123", "座0");
    const u1 = await registerUser("seat1_alive", "secret123", "座1");
    const u2 = await registerUser("seat2_dead", "secret123", "座2");
    const u3 = await registerUser("seat3_dead", "secret123", "座3");

    const created = (await (
      await fetch(`${baseUrl}/api/rooms`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u0.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ name: "语音隔离桌" }),
      })
    ).json()) as { room: RoomSummary; ws_url: string };

    const ws0 = await WsClientHelper.connect(`${wsBaseUrl}${created.ws_url}`);
    await ws0.nextJson(); // welcome

    const connectClient = async (u: TestUser): Promise<WsClientHelper> => {
      const joined = (await (
        await fetch(`${baseUrl}/api/rooms/${created.room.code}/join`, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${u.token}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({}),
        })
      ).json()) as { ws_url: string };
      const ws = await WsClientHelper.connect(`${wsBaseUrl}${joined.ws_url}`);
      await ws.nextJson(); // welcome
      return ws;
    };

    const ws1 = await connectClient(u1);
    await ws0.nextJson(); // peer_joined u1

    const ws2 = await connectClient(u2);
    await ws0.nextJson(); // peer_joined u2
    await ws1.nextJson(); // peer_joined u2

    const ws3 = await connectClient(u3);
    await ws0.nextJson(); // peer_joined u3
    await ws1.nextJson(); // peer_joined u3
    await ws2.nextJson(); // peer_joined u3

    // Host configures authoritative seats + alive_mask (seats 0 & 1 alive, seats 2 & 3 dead) + dead-voice isolation
    ws0.sendJson({
      t: "room.meta_update",
      p: {
        status: "playing",
        alive_mask: 0b0011,
        spectator_voice_isolation: true,
        seat_user_ids: [u0.user.id, u1.user.id, u2.user.id, u3.user.id],
      },
    });
    // Wait briefly for host meta_update to be processed
    ws0.sendJson({ t: "sys.ping" });
    await ws0.nextJson(); // sys.pong ensures meta_update was applied in order

    // 1) Dead seat 2 speaks (attempting to spoof seat=0 in byte[1]):
    //    - Server MUST overwrite byte[1] to 2
    //    - Dead seat 3 MUST receive it
    //    - Alive seats 0 & 1 MUST NOT receive it!
    const deadVoice = Buffer.alloc(4 + 8);
    deadVoice[0] = 0x01;
    deadVoice[1] = 0; // spoofed!
    deadVoice.writeUInt16LE(1234, 2);
    deadVoice.fill(0x5a, 4);

    ws2.sendBinary(deadVoice);

    const ws3GotVoice = await ws3.nextBinary();
    expect(ws3GotVoice[0]).toBe(0x01);
    expect(ws3GotVoice[1]).toBe(2); // authoritative seat overwritten!
    expect(ws3GotVoice.readUInt16LE(2)).toBe(1234);
    expect(ws3GotVoice.subarray(4).equals(Buffer.alloc(8, 0x5a))).toBe(true);

    await ws0.expectNoMessage();
    await ws1.expectNoMessage();
    await ws2.expectNoMessage();

    // 2) Alive seat 0 speaks (attempting to spoof seat=3 in byte[1]):
    //    - Server overwrites byte[1] to 0
    //    - All other peers (1, 2, 3) receive it!
    const aliveVoice = Buffer.alloc(4 + 6);
    aliveVoice[0] = 0x01;
    aliveVoice[1] = 3; // spoofed!
    aliveVoice.writeUInt16LE(4321, 2);
    aliveVoice.fill(0xa5, 4);

    ws0.sendBinary(aliveVoice);

    for (const receiver of [ws1, ws2, ws3]) {
      const got = await receiver.nextBinary();
      expect(got[0]).toBe(0x01);
      expect(got[1]).toBe(0);
      expect(got.readUInt16LE(2)).toBe(4321);
      expect(got.subarray(4).equals(Buffer.alloc(6, 0xa5))).toBe(true);
    }
    await ws0.expectNoMessage();

    // 3) Head look binary frame (0x02, 10 bytes): seat 1 sends with spoofed seat=3
    const lookFrame = Buffer.alloc(10);
    lookFrame[0] = 0x02;
    lookFrame[1] = 3; // spoofed!
    lookFrame.writeFloatLE(0.75, 2);
    lookFrame.writeFloatLE(-0.25, 6);

    ws1.sendBinary(lookFrame);

    for (const receiver of [ws0, ws2, ws3]) {
      const got = await receiver.nextBinary();
      expect(got.length).toBe(10);
      expect(got[0]).toBe(0x02);
      expect(got[1]).toBe(1); // authoritative seat overwritten!
      expect(got.readFloatLE(2)).toBeCloseTo(0.75, 5);
      expect(got.readFloatLE(6)).toBeCloseTo(-0.25, 5);
    }
    await ws1.expectNoMessage();

    await ws1.close();
    await ws2.close();
    await ws3.close();
    await ws0.close();
  });

  it("notifies connected peers on DELETE /api/rooms/:code and prunes stale rooms", async () => {
    await startServer({ rooms: { staleRoomMs: 50, pruneIntervalMs: 0 } });
    const host = await registerUser("del_host", "secret123", "解散房主");
    const guest = await registerUser("del_guest", "secret123", "被散牌客");

    const created = await readJson<{ room: RoomSummary; ws_url: string }>(
      await fetch(`${baseUrl}/api/rooms`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${host.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ name: "待解散牌桌" }),
      }),
    );
    const hostWs = await WsClientHelper.connect(`${wsBaseUrl}${created.ws_url}`);
    await hostWs.nextJson();

    const joined = await readJson<{ ws_url: string }>(
      await fetch(`${baseUrl}/api/rooms/${created.room.code}/join`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${guest.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
      }),
    );
    const guestWs = await WsClientHelper.connect(`${wsBaseUrl}${joined.ws_url}`);
    await guestWs.nextJson();
    await hostWs.nextJson(); // peer_joined

    const guestClosed = guestWs.waitClose();
    const delRes = await fetch(`${baseUrl}/api/rooms/${created.room.code}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${host.token}` },
    });
    expect(delRes.status).toBe(200);

    const guestNotice = await guestWs.nextJson();
    expect(guestNotice.t).toBe("sys.host_disconnected");
    await guestClosed;
    await hostWs.waitClose();

    // Create a room where host never connects -> stale room pruning removes it
    const stale = await readJson<{ room: RoomSummary }>(
      await fetch(`${baseUrl}/api/rooms`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${host.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ name: "无人连接房" }),
      }),
    );
    const pruned = bundle!.roomManager.pruneStaleRooms(Date.now() + 100);
    expect(pruned).toContain(stale.room.code);
    expect(bundle!.roomManager.getRoom(stale.room.code)).toBeUndefined();
  });

  it("persists users and sessions across restarts for both auto (sqlite) and json fallback drivers", async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "crooks-bar-test-"));
    try {
      for (const driver of ["auto", "json"] as const) {
        const dbPath = path.join(tmpDir, `store-${driver}.sqlite`);
        const s1 = createStorage({ dbPath, driver });
        const now = new Date().toISOString();
        s1.createUser({
          id: "u_persist_1",
          username: "PersistUser",
          username_lower: "persistuser",
          nickname: "老赌客",
          tag: "4242",
          preferred_char_id: "deadpan-shiba",
          password_hash: "aa".repeat(64),
          password_salt: "bb".repeat(16),
          created_at: now,
          updated_at: now,
        });
        s1.createSession({
          token: "cc".repeat(32),
          user_id: "u_persist_1",
          created_at: now,
          expires_at: new Date(Date.now() + 60_000).toISOString(),
        });
        s1.close();

        const s2 = createStorage({ dbPath, driver });
        const user = s2.getUserByUsernameLower("persistuser");
        expect(user?.nickname).toBe("老赌客");
        expect(user?.tag).toBe("4242");
        const sess = s2.getSession("cc".repeat(32));
        expect(sess?.user_id).toBe("u_persist_1");
        s2.close();
      }
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  it("enforces auth rate limits, room capacity caps, per-user room limits, and WS caps", async () => {
    await startServer({
      rateLimit: { enabled: true, windowMs: 60_000, authMax: 3, roomCreateMax: 10, apiMax: 100 },
      rooms: { maxRooms: 2, maxHostedRoomsPerUser: 1, wsTicketTtlMs: 50 },
      ws: { maxConnections: 2, maxConnectionsPerIp: 2 },
    });

    const u1 = await registerUser("cap_user_1");
    const u2 = await registerUser("cap_user_2");
    const u3 = await registerUser("cap_user_3");

    // 4th auth call from same IP hits 429 RATE_LIMITED
    const rlRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "cap_user_1", password: "secret123" }),
    });
    expect(rlRes.status).toBe(429);
    expect(rlRes.headers.get("retry-after")).toBeTruthy();
    const rlBody = await readJson<ApiErrorBody>(rlRes);
    expect(rlBody.error).toBe("RATE_LIMITED");

    // User 1 creates room #1 -> OK; creating room #2 -> 429 TOO_MANY_ROOMS
    const r1Res = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u1.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "Room One" }),
    });
    expect(r1Res.status).toBe(201);
    const r1 = await readJson<{ room: RoomSummary; ws_url: string }>(r1Res);

    const r1Dup = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u1.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "Room One Dup" }),
    });
    expect(r1Dup.status).toBe(429);
    expect((await readJson<ApiErrorBody>(r1Dup)).error).toBe("TOO_MANY_ROOMS");

    // User 2 creates room #2 -> OK; User 3 hits global maxRooms=2 -> 503 SERVER_FULL
    const r2Res = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u2.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "Room Two" }),
    });
    expect(r2Res.status).toBe(201);
    const r2 = await readJson<{ room: RoomSummary; ws_url: string }>(r2Res);

    const r3Res = await fetch(`${baseUrl}/api/rooms`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${u3.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ name: "Room Three" }),
    });
    expect(r3Res.status).toBe(503);
    expect((await readJson<ApiErrorBody>(r3Res)).error).toBe("SERVER_FULL");

    // Connect 2 WS peers (hits maxConnections=2), 3rd WS upgrade is rejected
    const ws1 = await WsClientHelper.connect(`${wsBaseUrl}${r1.ws_url}`);
    await ws1.nextJson();
    const ws2 = await WsClientHelper.connect(`${wsBaseUrl}${r2.ws_url}`);
    await ws2.nextJson();

    const join3 = await readJson<{ ws_url: string }>(
      await fetch(`${baseUrl}/api/rooms/${r1.room.code}/join`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u3.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
      }),
    );
    await expect(
      WsClientHelper.connect(`${wsBaseUrl}${join3.ws_url}`),
    ).rejects.toThrow();

    // Ticket TTL expiry check (wsTicketTtlMs = 50ms)
    await ws2.close();
    const joinExpired = await readJson<{ ws_url: string }>(
      await fetch(`${baseUrl}/api/rooms/${r1.room.code}/join`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${u3.token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
      }),
    );
    await new Promise((r) => setTimeout(r, 80));
    await expect(
      WsClientHelper.connect(`${wsBaseUrl}${joinExpired.ws_url}`),
    ).rejects.toThrow();

    await ws1.close();
  });

  it("serves static /updates/* files safely with proper cache headers and blocks path traversal", async () => {
    const tmpUpdates = fs.mkdtempSync(path.join(os.tmpdir(), "crooks-updates-"));
    try {
      fs.writeFileSync(
        path.join(tmpUpdates, "manifest.json"),
        JSON.stringify({ version: "0.2.1", notes: "修复联机稳定性" }),
        "utf8",
      );
      fs.writeFileSync(
        path.join(tmpUpdates, "patch-0.2.1.pck"),
        Buffer.from("GDPC_FAKE_PATCH_BYTES"),
      );

      await startServer({ updatesDir: tmpUpdates });

      const manifestRes = await fetch(`${baseUrl}/updates/manifest.json`);
      expect(manifestRes.status).toBe(200);
      expect(manifestRes.headers.get("cache-control")).toContain("no-cache");
      expect(await readJson<{ version: string }>(manifestRes)).toEqual({
        version: "0.2.1",
        notes: "修复联机稳定性",
      });

      const patchRes = await fetch(`${baseUrl}/updates/patch-0.2.1.pck`);
      expect(patchRes.status).toBe(200);
      expect(patchRes.headers.get("cache-control")).toContain("immutable");
      expect(await patchRes.text()).toBe("GDPC_FAKE_PATCH_BYTES");

      const missingRes = await fetch(`${baseUrl}/updates/missing.pck`);
      expect(missingRes.status).toBe(404);

      const badRes = await fetch(`${baseUrl}/updates/..%2Fpackage.json`);
      expect(badRes.status).toBe(400);
    } finally {
      fs.rmSync(tmpUpdates, { recursive: true, force: true });
    }
  });

  it("translates API error messages to English when Accept-Language: en is sent", async () => {
    await startServer();
    await registerUser("en_user", "secret123", "EnTester");

    const dupEn = await fetch(`${baseUrl}/api/auth/register`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept-Language": "en-US,en;q=0.9",
      },
      body: JSON.stringify({ username: "en_user", password: "secret123" }),
    });
    expect(dupEn.status).toBe(409);
    const dupBody = await readJson<ApiErrorBody>(dupEn);
    expect(dupBody.error).toBe("USERNAME_TAKEN");
    expect(dupBody.message.toLowerCase()).toContain("taken");

    const badLoginEn = await fetch(`${baseUrl}/api/auth/login`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept-Language": "en",
      },
      body: JSON.stringify({ username: "en_user", password: "wrong" }),
    });
    expect(badLoginEn.status).toBe(401);
    const badLoginBody = await readJson<ApiErrorBody>(badLoginEn);
    expect(badLoginBody.error).toBe("INVALID_CREDENTIALS");
    expect(badLoginBody.message.toLowerCase()).toContain("incorrect");
  });
});
