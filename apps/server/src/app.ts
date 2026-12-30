import cors from "@fastify/cors";
import Fastify, {
  type FastifyInstance,
  type FastifyReply,
  type FastifyRequest,
} from "fastify";
import { RoomManager, type RoomManagerOptions } from "./rooms.js";
import {
  UsernameTakenError,
  createStorage,
  generateSessionToken,
  generateUserId,
  generateUserTag,
  hashPassword,
  toPublicUser,
  verifyPassword,
  type Storage,
  type StorageOptions,
} from "./storage.js";
import {
  DEFAULT_CHAR_ID,
  SERVER_VERSION,
  SESSION_TTL_MS,
  VALID_ROOM_PRESETS,
  type PublicUser,
  type RoomPreset,
  type StoredSession,
  type StoredUser,
} from "./types.js";
import { WsRelay, type WsRelayOptions } from "./ws_relay.js";

const USERNAME_RE = /^[a-zA-Z0-9_]+$/;
const CHAR_ID_RE = /^[a-zA-Z0-9_-]+$/;

export interface BuildAppOptions {
  logger?: boolean | { level: string };
  storage?: StorageOptions;
  rooms?: RoomManagerOptions;
  ws?: WsRelayOptions;
}

export interface ServerBundle {
  app: FastifyInstance;
  storage: Storage;
  roomManager: RoomManager;
  wsRelay: WsRelay;
}

interface AuthContext {
  token: string;
  user: PublicUser;
}

function sendError(
  reply: FastifyReply,
  statusCode: number,
  error: string,
  message: string,
) {
  return reply.code(statusCode).send({ error, message });
}

function extractBearerToken(req: FastifyRequest): string | null {
  const header = req.headers.authorization;
  if (typeof header !== "string") return null;
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  if (!match) return null;
  const token = match[1].trim();
  return token.length > 0 ? token : null;
}

function asObjectBody(body: unknown): Record<string, unknown> {
  if (body && typeof body === "object" && !Array.isArray(body)) {
    return body as Record<string, unknown>;
  }
  return {};
}

export async function buildApp(
  options: BuildAppOptions = {},
): Promise<ServerBundle> {
  const app = Fastify({
    logger: options.logger ?? false,
  });

  await app.register(cors, {
    origin: true,
    methods: ["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization"],
  });

  const storage = createStorage(options.storage);
  const roomManager = new RoomManager(options.rooms);
  const wsRelay = new WsRelay(app.server, roomManager, options.ws);

  // Allow empty JSON bodies on POST/DELETE endpoints (common with HTTP clients like Godot HTTPRequest).
  app.removeContentTypeParser("application/json");
  app.addContentTypeParser(
    "application/json",
    { parseAs: "string" },
    (_req, body, done) => {
      const raw = typeof body === "string" ? body : body.toString("utf8");
      if (raw.trim().length === 0) {
        done(null, {});
        return;
      }
      try {
        done(null, JSON.parse(raw));
      } catch (err) {
        const parseErr = err instanceof Error ? err : new Error("Invalid JSON");
        (parseErr as Error & { statusCode?: number }).statusCode = 400;
        done(parseErr);
      }
    },
  );

  app.setErrorHandler((err, _req, reply) => {
    const statusCode =
      typeof (err as { statusCode?: unknown }).statusCode === "number"
        ? (err as { statusCode: number }).statusCode
        : 500;
    if (statusCode === 400) {
      return sendError(reply, 400, "INVALID_INPUT", "请求体格式无效");
    }
    app.log.error(err);
    return sendError(reply, statusCode, "INTERNAL_ERROR", "服务器内部错误");
  });

  function authenticate(
    req: FastifyRequest,
    reply: FastifyReply,
  ): AuthContext | null {
    const token = extractBearerToken(req);
    if (!token) {
      sendError(reply, 401, "UNAUTHORIZED", "登录状态已失效，请重新登录");
      return null;
    }

    const session = storage.getSession(token);
    if (!session) {
      sendError(reply, 401, "UNAUTHORIZED", "登录状态已失效，请重新登录");
      return null;
    }

    if (Date.parse(session.expires_at) <= Date.now()) {
      storage.deleteSession(token);
      sendError(reply, 401, "UNAUTHORIZED", "登录状态已失效，请重新登录");
      return null;
    }

    const storedUser = storage.getUserById(session.user_id);
    if (!storedUser) {
      storage.deleteSession(token);
      sendError(reply, 401, "UNAUTHORIZED", "登录状态已失效，请重新登录");
      return null;
    }

    const user = toPublicUser(storedUser);
    roomManager.markUserActive(user.id);
    return { token, user };
  }

  function issueSession(userId: string): StoredSession {
    const nowMs = Date.now();
    const session: StoredSession = {
      token: generateSessionToken(),
      user_id: userId,
      created_at: new Date(nowMs).toISOString(),
      expires_at: new Date(nowMs + SESSION_TTL_MS).toISOString(),
    };
    storage.createSession(session);
    roomManager.markUserActive(userId);
    return session;
  }

  // 1. Health check
  app.get("/healthz", async () => {
    const stats = roomManager.getStats();
    return {
      ok: true,
      version: SERVER_VERSION,
      online_users: stats.online_users,
      active_rooms: stats.active_rooms,
    };
  });

  // 2. Register
  app.post("/api/auth/register", async (req, reply) => {
    const body = asObjectBody(req.body);
    const rawUsername = body.username;
    const rawPassword = body.password;
    const rawNickname = body.nickname;

    if (typeof rawUsername !== "string") {
      return sendError(reply, 400, "INVALID_INPUT", "请输入账号");
    }
    const username = rawUsername.trim();
    if (username.length < 3 || username.length > 24) {
      return sendError(
        reply,
        400,
        "INVALID_INPUT",
        "账号长度需为 3~24 个字符",
      );
    }
    if (!USERNAME_RE.test(username)) {
      return sendError(
        reply,
        400,
        "INVALID_INPUT",
        "账号仅支持英文字母、数字和下划线",
      );
    }

    if (typeof rawPassword !== "string" || rawPassword.length < 6) {
      return sendError(reply, 400, "INVALID_INPUT", "密码长度至少为 6 位");
    }
    if (rawPassword.length > 128) {
      return sendError(reply, 400, "INVALID_INPUT", "密码长度不能超过 128 位");
    }

    let nickname: string;
    if (rawNickname === undefined || rawNickname === null) {
      nickname = username.slice(0, 16);
    } else if (typeof rawNickname !== "string") {
      return sendError(reply, 400, "INVALID_INPUT", "昵称格式无效");
    } else {
      const trimmedNick = rawNickname.trim();
      if (trimmedNick.length === 0) {
        nickname = username.slice(0, 16);
      } else if (trimmedNick.length > 16) {
        return sendError(
          reply,
          400,
          "INVALID_INPUT",
          "昵称长度需为 1~16 个字符",
        );
      } else {
        nickname = trimmedNick;
      }
    }

    const usernameLower = username.toLowerCase();
    if (storage.getUserByUsernameLower(usernameLower)) {
      return sendError(reply, 409, "USERNAME_TAKEN", "该账号已被注册");
    }

    const nowIso = new Date().toISOString();
    const { salt, hash } = hashPassword(rawPassword);
    const newUser: StoredUser = {
      id: generateUserId(),
      username,
      username_lower: usernameLower,
      nickname,
      tag: generateUserTag(),
      preferred_char_id: DEFAULT_CHAR_ID,
      password_hash: hash,
      password_salt: salt,
      created_at: nowIso,
      updated_at: nowIso,
    };

    try {
      storage.createUser(newUser);
    } catch (err: unknown) {
      if (err instanceof UsernameTakenError) {
        return sendError(reply, 409, "USERNAME_TAKEN", "该账号已被注册");
      }
      throw err;
    }

    const session = issueSession(newUser.id);
    return reply.code(201).send({
      token: session.token,
      expires_at: session.expires_at,
      user: toPublicUser(newUser),
    });
  });

  // 3. Login
  app.post("/api/auth/login", async (req, reply) => {
    const body = asObjectBody(req.body);
    const rawUsername = body.username;
    const rawPassword = body.password;

    if (typeof rawUsername !== "string" || typeof rawPassword !== "string") {
      return sendError(reply, 401, "INVALID_CREDENTIALS", "账号或密码错误");
    }

    const usernameLower = rawUsername.trim().toLowerCase();
    if (!usernameLower || !rawPassword) {
      return sendError(reply, 401, "INVALID_CREDENTIALS", "账号或密码错误");
    }

    const storedUser = storage.getUserByUsernameLower(usernameLower);
    if (
      !storedUser ||
      !verifyPassword(rawPassword, storedUser.password_salt, storedUser.password_hash)
    ) {
      return sendError(reply, 401, "INVALID_CREDENTIALS", "账号或密码错误");
    }

    const session = issueSession(storedUser.id);
    return reply.code(200).send({
      token: session.token,
      expires_at: session.expires_at,
      user: toPublicUser(storedUser),
    });
  });

  // 4. Current user
  app.get("/api/auth/me", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;
    return {
      user: auth.user,
      server_stats: roomManager.getStats(),
    };
  });

  // 5. Update profile
  app.patch("/api/auth/me", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;

    const body = asObjectBody(req.body);
    const patch: {
      nickname?: string;
      preferred_char_id?: string;
      updated_at: string;
    } = {
      updated_at: new Date().toISOString(),
    };

    if (body.nickname !== undefined) {
      if (typeof body.nickname !== "string") {
        return sendError(reply, 400, "INVALID_INPUT", "昵称格式无效");
      }
      const trimmed = body.nickname.trim();
      if (trimmed.length < 1 || trimmed.length > 16) {
        return sendError(
          reply,
          400,
          "INVALID_INPUT",
          "昵称长度需为 1~16 个字符",
        );
      }
      patch.nickname = trimmed;
    }

    if (body.preferred_char_id !== undefined) {
      if (typeof body.preferred_char_id !== "string") {
        return sendError(reply, 400, "INVALID_INPUT", "角色 ID 格式无效");
      }
      const trimmed = body.preferred_char_id.trim();
      if (
        trimmed.length < 1 ||
        trimmed.length > 32 ||
        !CHAR_ID_RE.test(trimmed)
      ) {
        return sendError(reply, 400, "INVALID_INPUT", "角色 ID 格式无效");
      }
      patch.preferred_char_id = trimmed;
    }

    const updated = storage.updateUserProfile(auth.user.id, patch);
    if (!updated) {
      return sendError(reply, 401, "UNAUTHORIZED", "登录状态已失效，请重新登录");
    }

    if (patch.nickname !== undefined) {
      roomManager.updateUserNickname(auth.user.id, patch.nickname);
    }

    return { user: toPublicUser(updated) };
  });

  // 6. Logout
  app.post("/api/auth/logout", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;
    storage.deleteSession(auth.token);
    roomManager.markUserOffline(auth.user.id);
    return { ok: true };
  });

  // 7. Create room
  app.post("/api/rooms", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;

    const body = asObjectBody(req.body);
    if (body.name !== undefined && typeof body.name !== "string") {
      return sendError(reply, 400, "INVALID_INPUT", "房间名称格式无效");
    }
    if (body.is_public !== undefined && typeof body.is_public !== "boolean") {
      return sendError(reply, 400, "INVALID_INPUT", "公开选项格式无效");
    }
    if (body.password !== undefined && typeof body.password !== "string") {
      return sendError(reply, 400, "INVALID_INPUT", "房间密码格式无效");
    }
    if (typeof body.password === "string" && body.password.length > 32) {
      return sendError(reply, 400, "INVALID_INPUT", "房间密码不能超过 32 位");
    }

    let preset: RoomPreset = "standard";
    if (body.preset !== undefined) {
      if (
        typeof body.preset !== "string" ||
        !VALID_ROOM_PRESETS.has(body.preset)
      ) {
        return sendError(reply, 400, "INVALID_INPUT", "不支持的玩法模式预设");
      }
      preset = body.preset as RoomPreset;
    }

    const rules =
      body.rules && typeof body.rules === "object" && !Array.isArray(body.rules)
        ? (body.rules as Record<string, unknown>)
        : undefined;

    const result = roomManager.createRoom(auth.user, {
      name: typeof body.name === "string" ? body.name : undefined,
      is_public: typeof body.is_public === "boolean" ? body.is_public : true,
      password: typeof body.password === "string" ? body.password : "",
      preset,
      rules,
      host_char_id:
        typeof body.host_char_id === "string" ? body.host_char_id : undefined,
      protocol_version:
        typeof body.protocol_version === "string"
          ? body.protocol_version
          : undefined,
    });

    return reply.code(201).send(result);
  });

  // 8. List public rooms
  app.get("/api/rooms", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;

    const q = (req.query ?? {}) as Record<string, unknown>;
    const status = q.status === "all" ? "all" : "lobby";
    const presetRaw = typeof q.preset === "string" ? q.preset : "all";
    const preset =
      presetRaw !== "all" && VALID_ROOM_PRESETS.has(presetRaw)
        ? (presetRaw as RoomPreset)
        : "all";
    const search = typeof q.q === "string" ? q.q : "";
    const parsedLimit =
      typeof q.limit === "string" || typeof q.limit === "number"
        ? Number(q.limit)
        : 30;
    const limit = Number.isFinite(parsedLimit) ? parsedLimit : 30;

    return roomManager.listPublicRooms({
      status,
      preset,
      q: search,
      limit,
    });
  });

  // 9. Join room by code
  app.post("/api/rooms/:code/join", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;

    const params = req.params as { code?: string };
    const code = params.code ?? "";
    const body = asObjectBody(req.body);

    const joinRes = roomManager.joinRoom(code, auth.user, {
      password: typeof body.password === "string" ? body.password : undefined,
      char_id: typeof body.char_id === "string" ? body.char_id : undefined,
      protocol_version:
        typeof body.protocol_version === "string"
          ? body.protocol_version
          : undefined,
      reconnect_token:
        typeof body.reconnect_token === "string"
          ? body.reconnect_token
          : undefined,
    });

    if (!joinRes.ok) {
      return sendError(reply, joinRes.statusCode, joinRes.error, joinRes.message);
    }
    return reply.code(200).send(joinRes.data);
  });

  // 10. Delete room (host only)
  app.delete("/api/rooms/:code", async (req, reply) => {
    const auth = authenticate(req, reply);
    if (!auth) return reply;

    const params = req.params as { code?: string };
    const room = roomManager.getRoom(params.code ?? "");
    if (!room) {
      return sendError(
        reply,
        404,
        "ROOM_NOT_FOUND",
        "未找到该房间，请检查房间码",
      );
    }
    if (room.host_user_id !== auth.user.id) {
      return sendError(reply, 403, "FORBIDDEN", "只有房主可以解散房间");
    }

    wsRelay.closeRoom(room.code, "房主已解散房间");
    return { ok: true };
  });

  app.addHook("onClose", async () => {
    wsRelay.close();
    roomManager.close();
    storage.close();
  });

  return { app, storage, roomManager, wsRelay };
}
