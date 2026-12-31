import crypto from "node:crypto";
import {
  MAX_ROOM_PLAYERS,
  VALID_ROOM_PRESETS,
  type PeerInfo,
  type PublicUser,
  type RoomMetaUpdatePayload,
  type RoomPreset,
  type RoomRecord,
  type RoomSummary,
  type RoomWsTicket,
  type ServerStats,
} from "./types.js";

export const ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
export const ROOM_CODE_LENGTH = 6;
const ONLINE_HTTP_TTL_MS = 5 * 60 * 1000;

export function normalizeRoomCode(raw: string): string {
  return raw.trim().replace(/[\s-]+/g, "").toUpperCase();
}

export interface CreateRoomInput {
  name?: string;
  is_public?: boolean;
  password?: string;
  preset?: RoomPreset;
  rules?: Record<string, unknown>;
  host_char_id?: string;
  protocol_version?: string;
}

export interface RoomTicketResponse {
  room: RoomSummary;
  ws_url: string;
  room_token: string;
  reconnect_token: string;
}

export interface ListRoomsQuery {
  status?: "lobby" | "all";
  preset?: "all" | RoomPreset;
  q?: string;
  limit?: number;
}

export interface JoinRoomInput {
  password?: string;
  char_id?: string;
  protocol_version?: string;
  reconnect_token?: string;
}

export type JoinRoomResult =
  | { ok: true; data: RoomTicketResponse }
  | { ok: false; statusCode: number; error: string; message: string };

export interface RoomManagerOptions {
  staleRoomMs?: number;
  pruneIntervalMs?: number;
  maxRooms?: number;
  maxHostedRoomsPerUser?: number;
  wsTicketTtlMs?: number;
}

export class RoomCapacityError extends Error {
  readonly code: "SERVER_FULL" | "TOO_MANY_ROOMS";
  readonly statusCode: number;
  constructor(
    code: "SERVER_FULL" | "TOO_MANY_ROOMS",
    statusCode: number,
    message: string,
  ) {
    super(message);
    this.name = "RoomCapacityError";
    this.code = code;
    this.statusCode = statusCode;
  }
}

export class RoomManager {
  private readonly rooms = new Map<string, RoomRecord>();
  private readonly recentAuthUsers = new Map<string, number>();
  private readonly staleRoomMs: number;
  private readonly maxRooms: number;
  private readonly maxHostedRoomsPerUser: number;
  private readonly wsTicketTtlMs: number;
  private pruneTimer: ReturnType<typeof setInterval> | null = null;

  constructor(options: RoomManagerOptions = {}) {
    this.staleRoomMs = options.staleRoomMs ?? 30_000;
    this.maxRooms = options.maxRooms ?? 200;
    this.maxHostedRoomsPerUser = options.maxHostedRoomsPerUser ?? 2;
    this.wsTicketTtlMs = options.wsTicketTtlMs ?? 60_000;
    const pruneIntervalMs = options.pruneIntervalMs ?? 10_000;
    if (pruneIntervalMs > 0) {
      this.pruneTimer = setInterval(() => {
        this.pruneStaleRooms();
      }, pruneIntervalMs);
      this.pruneTimer.unref();
    }
  }

  getMaxRooms(): number {
    return this.maxRooms;
  }

  markUserActive(userId: string): void {
    this.recentAuthUsers.set(userId, Date.now());
  }

  markUserOffline(userId: string): void {
    this.recentAuthUsers.delete(userId);
  }

  getStats(nowMs = Date.now()): ServerStats {
    const activeIds = new Set<string>();
    for (const [uid, lastSeen] of this.recentAuthUsers.entries()) {
      if (nowMs - lastSeen <= ONLINE_HTTP_TTL_MS) {
        activeIds.add(uid);
      } else {
        this.recentAuthUsers.delete(uid);
      }
    }
    for (const room of this.rooms.values()) {
      for (const uid of room.peers.keys()) {
        activeIds.add(uid);
      }
    }
    return {
      online_users: activeIds.size,
      active_rooms: this.rooms.size,
    };
  }

  getRoom(rawCode: string): RoomRecord | undefined {
    const code = normalizeRoomCode(rawCode);
    return this.rooms.get(code);
  }

  allRooms(): IterableIterator<RoomRecord> {
    return this.rooms.values();
  }

  toRoomSummary(room: RoomRecord): RoomSummary {
    const playerCount =
      room.reported_player_count !== null
        ? room.reported_player_count
        : Math.min(
            room.max_players,
            Math.max(room.peers.size, room.members.size),
          );
    return {
      code: room.code,
      name: room.name,
      host_user_id: room.host_user_id,
      host_nickname: room.host_nickname,
      is_public: room.is_public,
      has_password: room.password.length > 0,
      preset: room.preset,
      status: room.status,
      player_count: playerCount,
      max_players: room.max_players,
      created_at: room.created_at,
    };
  }

  private generateUniqueRoomCode(): string {
    for (let attempt = 0; attempt < 128; attempt += 1) {
      let code = "";
      for (let i = 0; i < ROOM_CODE_LENGTH; i += 1) {
        code += ROOM_CODE_ALPHABET[crypto.randomInt(0, ROOM_CODE_ALPHABET.length)];
      }
      if (!this.rooms.has(code)) {
        return code;
      }
    }
    throw new Error("Unable to allocate unique room code");
  }

  createRoom(host: PublicUser, opts: CreateRoomInput = {}): RoomTicketResponse {
    const nowMs = Date.now();
    // Reclaim any stale rooms before enforcing capacity caps.
    if (this.rooms.size >= this.maxRooms) {
      this.pruneStaleRooms(nowMs);
    }
    if (this.maxRooms > 0 && this.rooms.size >= this.maxRooms) {
      throw new RoomCapacityError(
        "SERVER_FULL",
        503,
        "当前酒馆已满座，请稍后再试",
      );
    }

    if (this.maxHostedRoomsPerUser > 0) {
      let hostedCount = 0;
      for (const existing of this.rooms.values()) {
        if (existing.host_user_id === host.id) {
          hostedCount += 1;
        }
      }
      if (hostedCount >= this.maxHostedRoomsPerUser) {
        this.pruneStaleRooms(nowMs);
        hostedCount = 0;
        for (const existing of this.rooms.values()) {
          if (existing.host_user_id === host.id) {
            hostedCount += 1;
          }
        }
      }
      if (hostedCount >= this.maxHostedRoomsPerUser) {
        throw new RoomCapacityError(
          "TOO_MANY_ROOMS",
          429,
          "你创建的房间已达上限，请先关闭旧房间",
        );
      }
    }

    const nowIso = new Date(nowMs).toISOString();
    const code = this.generateUniqueRoomCode();
    const trimmedName = typeof opts.name === "string" ? opts.name.trim() : "";
    const roomName =
      trimmedName.length > 0
        ? trimmedName.slice(0, 32)
        : `${host.nickname}的牌桌`;
    const isPublic = opts.is_public ?? true;
    const password = typeof opts.password === "string" ? opts.password : "";
    const preset: RoomPreset =
      opts.preset && VALID_ROOM_PRESETS.has(opts.preset)
        ? opts.preset
        : "standard";
    const rules =
      opts.rules && typeof opts.rules === "object" && !Array.isArray(opts.rules)
        ? { ...opts.rules }
        : {};
    const protocolVersion =
      typeof opts.protocol_version === "string"
        ? opts.protocol_version.trim()
        : "";

    const roomToken = crypto.randomBytes(24).toString("hex");
    const reconnectToken = crypto.randomBytes(24).toString("hex");

    const hostInfo: PeerInfo = {
      user_id: host.id,
      nickname: host.nickname,
      tag: host.tag,
      role: "host",
    };

    const record: RoomRecord = {
      code,
      name: roomName,
      host_user_id: host.id,
      host_nickname: host.nickname,
      is_public: isPublic,
      password,
      preset,
      rules,
      protocol_version: protocolVersion,
      status: "lobby",
      max_players: MAX_ROOM_PLAYERS,
      reported_player_count: null,
      created_at: nowIso,
      created_at_ms: nowMs,
      host_ever_connected: false,
      last_activity_ms: nowMs,
      alive_mask: 0x0f,
      spectator_voice_isolation: false,
      seat_user_ids: ["", "", "", ""],
      members: new Map([[host.id, hostInfo]]),
      reconnect_tokens: new Map([[host.id, reconnectToken]]),
      ws_tokens: new Map([
        [
          roomToken,
          {
            token: roomToken,
            room_code: code,
            user_id: host.id,
            nickname: host.nickname,
            tag: host.tag,
            role: "host",
            is_reconnect: false,
            created_at_ms: nowMs,
          },
        ],
      ]),
      peers: new Map(),
    };

    this.rooms.set(code, record);

    return {
      room: this.toRoomSummary(record),
      ws_url: `/ws/rooms/${code}?token=${roomToken}`,
      room_token: roomToken,
      reconnect_token: reconnectToken,
    };
  }

  listPublicRooms(query: ListRoomsQuery = {}): {
    rooms: RoomSummary[];
    stats: ServerStats;
  } {
    const statusFilter = query.status === "all" ? "all" : "lobby";
    const presetFilter =
      query.preset && query.preset !== "all" && VALID_ROOM_PRESETS.has(query.preset)
        ? query.preset
        : "all";
    const search = typeof query.q === "string" ? query.q.trim().toLowerCase() : "";
    const normalizedSearchCode = search ? normalizeRoomCode(search).toLowerCase() : "";
    const rawLimit = query.limit ?? 30;
    const limit = Math.max(1, Math.min(50, Math.floor(rawLimit)));

    const matched: RoomRecord[] = [];
    for (const room of this.rooms.values()) {
      if (!room.is_public) continue;
      if (statusFilter === "lobby" && room.status !== "lobby") continue;
      if (presetFilter !== "all" && room.preset !== presetFilter) continue;
      if (search) {
        const inCode =
          room.code.toLowerCase().includes(search) ||
          (normalizedSearchCode.length > 0 &&
            room.code.toLowerCase().includes(normalizedSearchCode));
        const inName = room.name.toLowerCase().includes(search);
        const inHost = room.host_nickname.toLowerCase().includes(search);
        if (!inCode && !inName && !inHost) continue;
      }
      matched.push(room);
    }

    matched.sort((a, b) => b.created_at_ms - a.created_at_ms);

    return {
      rooms: matched.slice(0, limit).map((r) => this.toRoomSummary(r)),
      stats: this.getStats(),
    };
  }

  joinRoom(
    rawCode: string,
    user: PublicUser,
    opts: JoinRoomInput = {},
  ): JoinRoomResult {
    const code = normalizeRoomCode(rawCode);
    const room = this.rooms.get(code);
    if (!room) {
      return {
        ok: false,
        statusCode: 404,
        error: "ROOM_NOT_FOUND",
        message: "未找到该房间，请检查房间码",
      };
    }

    const clientProto =
      typeof opts.protocol_version === "string"
        ? opts.protocol_version.trim()
        : "";
    if (
      room.protocol_version.length > 0 &&
      clientProto.length > 0 &&
      clientProto !== room.protocol_version
    ) {
      return {
        ok: false,
        statusCode: 409,
        error: "PROTOCOL_MISMATCH",
        message: "客户端版本与房主不一致，请更新客户端",
      };
    }

    const existingReconnect = room.reconnect_tokens.get(user.id);
    const providedReconnect =
      typeof opts.reconnect_token === "string" ? opts.reconnect_token.trim() : "";
    const isValidReconnect =
      providedReconnect.length > 0 &&
      existingReconnect !== undefined &&
      existingReconnect === providedReconnect;

    const isHost = user.id === room.host_user_id;

    if (!isValidReconnect && !isHost && room.password.length > 0) {
      const providedPassword =
        typeof opts.password === "string" ? opts.password : "";
      if (providedPassword !== room.password) {
        return {
          ok: false,
          statusCode: 403,
          error: "WRONG_PASSWORD",
          message: "房间密码错误",
        };
      }
    }

    if (!isValidReconnect && room.status === "playing") {
      return {
        ok: false,
        statusCode: 409,
        error: "MATCH_IN_PROGRESS",
        message: "该牌局已经开始，无法中途加入",
      };
    }

    const alreadyMember = room.members.has(user.id);
    if (
      !isValidReconnect &&
      !alreadyMember &&
      room.members.size >= room.max_players
    ) {
      return {
        ok: false,
        statusCode: 409,
        error: "ROOM_FULL",
        message: "该牌桌已满员 (4/4)",
      };
    }

    const nowMs = Date.now();
    const role = isHost ? "host" : "client";
    const roomToken = crypto.randomBytes(24).toString("hex");
    const reconnectToken =
      existingReconnect ?? crypto.randomBytes(24).toString("hex");

    room.members.set(user.id, {
      user_id: user.id,
      nickname: user.nickname,
      tag: user.tag,
      role,
    });
    room.reconnect_tokens.set(user.id, reconnectToken);
    room.ws_tokens.set(roomToken, {
      token: roomToken,
      room_code: room.code,
      user_id: user.id,
      nickname: user.nickname,
      tag: user.tag,
      role,
      is_reconnect: isValidReconnect,
      created_at_ms: nowMs,
    });
    room.last_activity_ms = nowMs;

    return {
      ok: true,
      data: {
        room: this.toRoomSummary(room),
        ws_url: `/ws/rooms/${room.code}?token=${roomToken}`,
        room_token: roomToken,
        reconnect_token: reconnectToken,
      },
    };
  }

  consumeWsTicket(
    rawCode: string,
    token: string,
    nowMs = Date.now(),
  ): { room: RoomRecord; ticket: RoomWsTicket } | null {
    const code = normalizeRoomCode(rawCode);
    const room = this.rooms.get(code);
    if (!room) return null;
    const ticket = room.ws_tokens.get(token);
    if (!ticket || ticket.room_code !== room.code) {
      return null;
    }
    room.ws_tokens.delete(token);
    if (
      this.wsTicketTtlMs > 0 &&
      nowMs - ticket.created_at_ms > this.wsTicketTtlMs
    ) {
      return null;
    }
    return { room, ticket };
  }

  applyMetaUpdate(room: RoomRecord, payload: RoomMetaUpdatePayload): void {
    if (payload.status === "lobby" || payload.status === "playing") {
      room.status = payload.status;
    }
    if (
      typeof payload.player_count === "number" &&
      Number.isFinite(payload.player_count)
    ) {
      room.reported_player_count = Math.max(
        1,
        Math.min(room.max_players, Math.floor(payload.player_count)),
      );
    }
    if (
      typeof payload.preset === "string" &&
      VALID_ROOM_PRESETS.has(payload.preset)
    ) {
      room.preset = payload.preset;
    }
    if (
      typeof payload.alive_mask === "number" &&
      Number.isFinite(payload.alive_mask)
    ) {
      room.alive_mask = Math.floor(payload.alive_mask) & 0x0f;
    }
    if (typeof payload.spectator_voice_isolation === "boolean") {
      room.spectator_voice_isolation = payload.spectator_voice_isolation;
    }
    if (Array.isArray(payload.seat_user_ids)) {
      const next: [string, string, string, string] = ["", "", "", ""];
      for (let i = 0; i < 4; i += 1) {
        const entry = payload.seat_user_ids[i];
        next[i] = typeof entry === "string" ? entry : "";
      }
      room.seat_user_ids = next;
    }
    room.last_activity_ms = Date.now();
  }

  updateUserNickname(userId: string, nickname: string): void {
    for (const room of this.rooms.values()) {
      if (room.host_user_id === userId) {
        room.host_nickname = nickname;
      }
      const member = room.members.get(userId);
      if (member) {
        member.nickname = nickname;
      }
      const peer = room.peers.get(userId);
      if (peer) {
        peer.nickname = nickname;
      }
    }
  }

  deleteRoom(rawCode: string): boolean {
    const code = normalizeRoomCode(rawCode);
    return this.rooms.delete(code);
  }

  pruneStaleRooms(nowMs = Date.now()): string[] {
    const pruned: string[] = [];
    for (const [code, room] of this.rooms.entries()) {
      const neverConnectedExpired =
        !room.host_ever_connected && nowMs - room.created_at_ms >= this.staleRoomMs;
      const emptyExpired =
        room.host_ever_connected &&
        room.peers.size === 0 &&
        nowMs - room.last_activity_ms >= this.staleRoomMs;
      if (neverConnectedExpired || emptyExpired) {
        this.rooms.delete(code);
        pruned.push(code);
        continue;
      }
      if (this.wsTicketTtlMs > 0 && room.ws_tokens.size > 0) {
        for (const [tok, ticket] of room.ws_tokens.entries()) {
          if (nowMs - ticket.created_at_ms > this.wsTicketTtlMs) {
            room.ws_tokens.delete(tok);
          }
        }
      }
    }
    return pruned;
  }

  close(): void {
    if (this.pruneTimer) {
      clearInterval(this.pruneTimer);
      this.pruneTimer = null;
    }
    this.rooms.clear();
    this.recentAuthUsers.clear();
  }
}
