import type { IncomingMessage } from "node:http";
import type { Server as HttpServer } from "node:http";
import type { Duplex } from "node:stream";
import { WebSocket, WebSocketServer, type RawData } from "ws";
import type { RoomManager } from "./rooms.js";
import type {
  ConnectedPeer,
  PeerInfo,
  RelayEnvelope,
  RoomMetaUpdatePayload,
  RoomRecord,
} from "./types.js";

const WS_ROOM_PATH_RE = /^\/ws\/rooms\/([^/]+)$/;
const VOICE_FRAME_TYPE = 0x01;
const LOOK_FRAME_TYPE = 0x02;
const VOICE_MIN_BYTES = 4; // 1B type + 1B seat + 2B rms_u16_le
const VOICE_MAX_BYTES = 4 + 480; // <= 480B mu-law payload
const LOOK_FRAME_BYTES = 10; // 1B type + 1B seat + 4B yaw_f32_le + 4B pitch_f32_le
const VOICE_MAX_BUFFERED_BYTES = 4096;
const LOOK_MAX_BUFFERED_BYTES = 2048;

export interface WsRelayOptions {
  heartbeatTimeoutMs?: number;
  heartbeatSweepMs?: number;
  maxConnections?: number;
  maxConnectionsPerIp?: number;
  maxTextMessagesPerSec?: number;
  trustProxy?: boolean;
}

function rawDataToBuffer(data: RawData): Buffer {
  if (Buffer.isBuffer(data)) {
    return data;
  }
  if (Array.isArray(data)) {
    return Buffer.concat(data);
  }
  return Buffer.from(data);
}

function sendJson(ws: WebSocket, frame: RelayEnvelope): void {
  if (ws.readyState !== WebSocket.OPEN) return;
  ws.send(JSON.stringify(frame));
}

function toPeerInfo(peer: ConnectedPeer): PeerInfo {
  return {
    user_id: peer.user_id,
    nickname: peer.nickname,
    tag: peer.tag,
    role: peer.role,
  };
}

export class WsRelay {
  private readonly wss: WebSocketServer;
  private readonly roomManager: RoomManager;
  private readonly heartbeatTimeoutMs: number;
  private readonly maxConnections: number;
  private readonly maxConnectionsPerIp: number;
  private readonly maxTextMessagesPerSec: number;
  private readonly trustProxy: boolean;
  private readonly connectionsByIp = new Map<string, number>();
  private readonly textRateByWs = new WeakMap<
    WebSocket,
    { windowStartMs: number; count: number }
  >();
  private activeConnections = 0;
  private sweepTimer: ReturnType<typeof setInterval> | null = null;

  constructor(
    httpServer: HttpServer,
    roomManager: RoomManager,
    options: WsRelayOptions = {},
  ) {
    this.roomManager = roomManager;
    this.heartbeatTimeoutMs = options.heartbeatTimeoutMs ?? 30_000;
    this.maxConnections = options.maxConnections ?? 1000;
    this.maxConnectionsPerIp = options.maxConnectionsPerIp ?? 24;
    this.maxTextMessagesPerSec = options.maxTextMessagesPerSec ?? 60;
    this.trustProxy = options.trustProxy ?? true;
    const heartbeatSweepMs = options.heartbeatSweepMs ?? 10_000;

    this.wss = new WebSocketServer({
      noServer: true,
      maxPayload: 64 * 1024,
    });

    httpServer.on("upgrade", (req, socket, head) => {
      this.handleUpgrade(req, socket, head);
    });

    if (heartbeatSweepMs > 0) {
      this.sweepTimer = setInterval(() => {
        this.sweepDeadConnections();
      }, heartbeatSweepMs);
      this.sweepTimer.unref();
    }
  }

  getActiveConnections(): number {
    return this.activeConnections;
  }

  private extractClientIp(req: IncomingMessage): string {
    if (this.trustProxy) {
      const xff = req.headers["x-forwarded-for"];
      if (typeof xff === "string" && xff.trim().length > 0) {
        const first = xff.split(",")[0]?.trim();
        if (first) return first;
      }
      const xri = req.headers["x-real-ip"];
      if (typeof xri === "string" && xri.trim().length > 0) {
        return xri.trim();
      }
    }
    return req.socket.remoteAddress ?? "unknown";
  }

  private incrementIpCount(ip: string): void {
    this.activeConnections += 1;
    this.connectionsByIp.set(ip, (this.connectionsByIp.get(ip) ?? 0) + 1);
  }

  private decrementIpCount(ip: string): void {
    this.activeConnections = Math.max(0, this.activeConnections - 1);
    const cur = this.connectionsByIp.get(ip) ?? 0;
    if (cur <= 1) {
      this.connectionsByIp.delete(ip);
    } else {
      this.connectionsByIp.set(ip, cur - 1);
    }
  }

  private rejectUpgrade(socket: Duplex, statusLine: string): void {
    socket.write(`HTTP/1.1 ${statusLine}\r\nConnection: close\r\n\r\n`);
    socket.destroy();
  }

  private handleUpgrade(req: IncomingMessage, socket: Duplex, head: Buffer): void {
    let parsedUrl: URL;
    try {
      parsedUrl = new URL(req.url ?? "/", "http://localhost");
    } catch {
      this.rejectUpgrade(socket, "400 Bad Request");
      return;
    }

    const match = WS_ROOM_PATH_RE.exec(parsedUrl.pathname);
    if (!match) {
      this.rejectUpgrade(socket, "404 Not Found");
      return;
    }

    const rawCode = decodeURIComponent(match[1]);
    const token = parsedUrl.searchParams.get("token") ?? "";
    if (!token) {
      this.rejectUpgrade(socket, "401 Unauthorized");
      return;
    }

    const clientIp = this.extractClientIp(req);
    if (
      this.maxConnections > 0 &&
      this.activeConnections >= this.maxConnections
    ) {
      this.rejectUpgrade(socket, "503 Service Unavailable");
      return;
    }
    if (
      this.maxConnectionsPerIp > 0 &&
      (this.connectionsByIp.get(clientIp) ?? 0) >= this.maxConnectionsPerIp
    ) {
      this.rejectUpgrade(socket, "429 Too Many Requests");
      return;
    }

    const auth = this.roomManager.consumeWsTicket(rawCode, token);
    if (!auth) {
      this.rejectUpgrade(socket, "401 Unauthorized");
      return;
    }

    this.wss.handleUpgrade(req, socket, head, (ws) => {
      this.attachPeer(
        auth.room,
        ws,
        {
          user_id: auth.ticket.user_id,
          nickname: auth.ticket.nickname,
          tag: auth.ticket.tag,
          role: auth.ticket.role,
        },
        clientIp,
      );
    });
  }

  private attachPeer(
    room: RoomRecord,
    ws: WebSocket,
    info: PeerInfo,
    clientIp: string,
  ): void {
    // Supersede an existing connection for the same user in this room if present.
    const previous = room.peers.get(info.user_id);
    if (previous) {
      previous.superseded = true;
      try {
        previous.ws.close(4000, "replaced");
      } catch {
        // Ignore close errors on stale socket.
      }
    }

    this.incrementIpCount(clientIp);
    const nowMs = Date.now();
    const peer: ConnectedPeer = {
      ...info,
      ws,
      last_seen_ms: nowMs,
      superseded: false,
    };

    room.peers.set(peer.user_id, peer);
    room.members.set(peer.user_id, {
      user_id: peer.user_id,
      nickname: peer.nickname,
      tag: peer.tag,
      role: peer.role,
    });
    if (peer.role === "host") {
      room.host_ever_connected = true;
    }
    room.reported_player_count = null;
    room.last_activity_ms = nowMs;

    const peersSnapshot = Array.from(room.peers.values()).map(toPeerInfo);
    sendJson(ws, {
      t: "sys.welcome",
      p: {
        user_id: peer.user_id,
        nickname: peer.nickname,
        tag: peer.tag,
        role: peer.role,
        room: this.roomManager.toRoomSummary(room),
        peers: peersSnapshot,
      },
    });

    const joinedMsg: RelayEnvelope = {
      t: "sys.peer_joined",
      p: {
        user_id: peer.user_id,
        nickname: peer.nickname,
        tag: peer.tag,
        role: peer.role,
      },
    };
    for (const other of room.peers.values()) {
      if (other.user_id !== peer.user_id) {
        sendJson(other.ws, joinedMsg);
      }
    }

    ws.on("pong", () => {
      peer.last_seen_ms = Date.now();
    });

    ws.on("message", (rawData, isBinary) => {
      const msgNow = Date.now();
      peer.last_seen_ms = msgNow;
      room.last_activity_ms = msgNow;
      if (isBinary) {
        this.handleBinaryFrame(room, peer, rawDataToBuffer(rawData));
      } else {
        if (!this.allowTextFrame(ws, msgNow)) {
          sendJson(peer.ws, {
            t: "sys.error",
            p: { error: "RATE_LIMITED", message: "发送消息过于频繁，请稍后再试" },
          });
          return;
        }
        this.handleTextFrame(room, peer, rawDataToBuffer(rawData).toString("utf8"));
      }
    });

    let cleaned = false;
    const onDisconnect = () => {
      if (cleaned) return;
      cleaned = true;
      this.decrementIpCount(clientIp);
      this.handleDisconnect(room, peer);
    };

    ws.on("close", onDisconnect);
    ws.on("error", onDisconnect);
  }

  private allowTextFrame(ws: WebSocket, nowMs: number): boolean {
    if (this.maxTextMessagesPerSec <= 0) return true;
    const entry = this.textRateByWs.get(ws);
    if (!entry || nowMs - entry.windowStartMs >= 1000) {
      this.textRateByWs.set(ws, { windowStartMs: nowMs, count: 1 });
      return true;
    }
    entry.count += 1;
    return entry.count <= this.maxTextMessagesPerSec;
  }

  private handleTextFrame(
    room: RoomRecord,
    peer: ConnectedPeer,
    text: string,
  ): void {
    let parsed: unknown;
    try {
      parsed = JSON.parse(text);
    } catch {
      sendJson(peer.ws, {
        t: "sys.error",
        p: { error: "INVALID_JSON", message: "消息格式错误" },
      });
      return;
    }

    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      sendJson(peer.ws, {
        t: "sys.error",
        p: { error: "INVALID_FRAME", message: "消息必须为 JSON 对象" },
      });
      return;
    }

    const msg = parsed as RelayEnvelope;
    if (typeof msg.t !== "string" || msg.t.length === 0) {
      sendJson(peer.ws, {
        t: "sys.error",
        p: { error: "INVALID_FRAME", message: "缺少消息类型字段 t" },
      });
      return;
    }

    if (msg.t === "sys.ping") {
      sendJson(peer.ws, {
        t: "sys.pong",
        p: { ts: Date.now() },
      });
      return;
    }

    if (msg.t === "room.meta_update") {
      if (peer.role !== "host") {
        sendJson(peer.ws, {
          t: "sys.error",
          p: { error: "FORBIDDEN", message: "仅房主可更新房间状态" },
        });
        return;
      }
      if (msg.p && typeof msg.p === "object" && !Array.isArray(msg.p)) {
        this.roomManager.applyMetaUpdate(room, msg.p as RoomMetaUpdatePayload);
      }
      return;
    }

    // Relay routing — ALWAYS overwrite `from` with authenticated user_id.
    const outgoing: RelayEnvelope = {
      t: msg.t,
      from: peer.user_id,
    };
    if (typeof msg.to === "string") {
      outgoing.to = msg.to;
    }
    if (typeof msg.seq === "number" && Number.isFinite(msg.seq)) {
      outgoing.seq = msg.seq;
    }
    if (msg.p !== undefined && typeof msg.p === "object" && msg.p !== null) {
      outgoing.p = msg.p;
    }

    if (peer.role === "client") {
      if (msg.to !== "host") {
        sendJson(peer.ws, {
          t: "sys.error",
          p: {
            error: "FORBIDDEN_TARGET",
            message: "客户端仅允许向房主发送消息",
          },
        });
        return;
      }
      const hostPeer = room.peers.get(room.host_user_id);
      if (hostPeer) {
        sendJson(hostPeer.ws, outgoing);
      }
      return;
    }

    // Host routing
    if (msg.to === "all") {
      for (const other of room.peers.values()) {
        if (other.user_id !== peer.user_id) {
          sendJson(other.ws, outgoing);
        }
      }
      return;
    }

    if (typeof msg.to === "string" && msg.to.length > 0 && msg.to !== "host") {
      const target = room.peers.get(msg.to);
      if (target && target.user_id !== peer.user_id) {
        sendJson(target.ws, outgoing);
      }
      return;
    }

    sendJson(peer.ws, {
      t: "sys.error",
      p: { error: "INVALID_TARGET", message: "无效的消息发送目标" },
    });
  }

  private handleBinaryFrame(
    room: RoomRecord,
    peer: ConnectedPeer,
    buf: Buffer,
  ): void {
    if (buf.length < 1) return;
    const frameType = buf[0];

    if (frameType === VOICE_FRAME_TYPE) {
      if (buf.length < VOICE_MIN_BYTES || buf.length > VOICE_MAX_BYTES) {
        return;
      }
      const out = Buffer.from(buf);
      const senderSeat = room.seat_user_ids.indexOf(peer.user_id);
      if (senderSeat >= 0 && senderSeat <= 3) {
        out[1] = senderSeat;
      }
      const effectiveSenderSeat = senderSeat >= 0 ? senderSeat : out[1];
      const senderIsDead =
        effectiveSenderSeat >= 0 &&
        effectiveSenderSeat <= 3 &&
        (room.alive_mask & (1 << effectiveSenderSeat)) === 0;
      const isolateDeadVoice = room.spectator_voice_isolation && senderIsDead;

      for (const other of room.peers.values()) {
        if (other.user_id === peer.user_id) continue;
        if (
          other.ws.readyState !== WebSocket.OPEN ||
          other.ws.bufferedAmount > VOICE_MAX_BUFFERED_BYTES
        ) {
          continue;
        }
        if (isolateDeadVoice) {
          const otherSeat = room.seat_user_ids.indexOf(other.user_id);
          const otherIsDead =
            otherSeat >= 0 &&
            otherSeat <= 3 &&
            (room.alive_mask & (1 << otherSeat)) === 0;
          if (!otherIsDead) {
            continue;
          }
        }
        other.ws.send(out, { binary: true });
      }
      return;
    }

    if (frameType === LOOK_FRAME_TYPE) {
      if (buf.length !== LOOK_FRAME_BYTES) {
        return;
      }
      const out = Buffer.from(buf);
      const senderSeat = room.seat_user_ids.indexOf(peer.user_id);
      if (senderSeat >= 0 && senderSeat <= 3) {
        out[1] = senderSeat;
      }
      for (const other of room.peers.values()) {
        if (other.user_id === peer.user_id) continue;
        if (
          other.ws.readyState !== WebSocket.OPEN ||
          other.ws.bufferedAmount > LOOK_MAX_BUFFERED_BYTES
        ) {
          continue;
        }
        other.ws.send(out, { binary: true });
      }
    }
  }

  private handleDisconnect(room: RoomRecord, peer: ConnectedPeer): void {
    if (peer.superseded) return;

    // Only clean up if this peer is still the active entry in the room.
    const current = room.peers.get(peer.user_id);
    if (current === peer) {
      room.peers.delete(peer.user_id);
    }

    // Room may already have been deleted by closeRoom().
    if (!this.roomManager.getRoom(room.code)) {
      return;
    }

    if (peer.role === "host") {
      this.closeRoom(room.code, "房主已离开房间");
      return;
    }

    // Client disconnected: keep reconnect token if playing, otherwise remove membership.
    room.members.delete(peer.user_id);
    if (room.status !== "playing") {
      room.reconnect_tokens.delete(peer.user_id);
    }
    room.reported_player_count = null;
    room.last_activity_ms = Date.now();

    const leftMsg: RelayEnvelope = {
      t: "sys.peer_left",
      p: { user_id: peer.user_id },
    };
    for (const other of room.peers.values()) {
      sendJson(other.ws, leftMsg);
    }
  }

  closeRoom(rawCode: string, reason = "房主已离开房间"): boolean {
    const room = this.roomManager.getRoom(rawCode);
    if (!room) return false;

    this.roomManager.deleteRoom(room.code);

    const notice: RelayEnvelope = {
      t: "sys.host_disconnected",
      p: { reason },
    };

    const encodedNotice = JSON.stringify(notice);
    for (const peer of room.peers.values()) {
      peer.superseded = true;
      if (peer.ws.readyState === WebSocket.OPEN) {
        peer.ws.send(encodedNotice, () => {
          try {
            peer.ws.close(4001, "host_disconnected");
          } catch {
            // Ignore close errors.
          }
        });
      }
    }
    room.peers.clear();
    return true;
  }

  private sweepDeadConnections(): void {
    const now = Date.now();
    const pingThresholdMs = Math.max(5_000, Math.floor(this.heartbeatTimeoutMs * 0.5));
    for (const room of this.roomManager.allRooms()) {
      for (const peer of room.peers.values()) {
        const idleMs = now - peer.last_seen_ms;
        if (idleMs > this.heartbeatTimeoutMs) {
          try {
            peer.ws.terminate();
          } catch {
            // Ignore terminate errors.
          }
        } else if (
          idleMs >= pingThresholdMs &&
          peer.ws.readyState === WebSocket.OPEN
        ) {
          try {
            peer.ws.ping();
          } catch {
            // Ignore ping errors on closing sockets.
          }
        }
      }
    }
  }

  close(): void {
    if (this.sweepTimer) {
      clearInterval(this.sweepTimer);
      this.sweepTimer = null;
    }
    const activeCodes = Array.from(this.roomManager.allRooms()).map(
      (r) => r.code,
    );
    for (const code of activeCodes) {
      this.closeRoom(code, "服务器正在维护重启，请稍后重新进入");
    }
    for (const client of this.wss.clients) {
      try {
        client.terminate();
      } catch {
        // Ignore terminate errors.
      }
    }
    this.connectionsByIp.clear();
    this.activeConnections = 0;
    this.wss.close();
  }
}
