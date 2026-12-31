import fs from "node:fs";
import path from "node:path";
import cors from "@fastify/cors";
import Fastify, {
  type FastifyInstance,
  type FastifyReply,
  type FastifyRequest,
} from "fastify";
import { InMemoryRateLimiter, type RateLimitRule } from "./rate_limit.js";
import {
  RoomCapacityError,
  RoomManager,
  type RoomManagerOptions,
} from "./rooms.js";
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
const SAFE_UPDATE_FILE_RE = /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$/;

export interface RateLimitOptions {
  enabled?: boolean;
  windowMs?: number;
  authMax?: number;
  roomCreateMax?: number;
  apiMax?: number;
}

export interface BuildAppOptions {
  logger?: boolean | { level: string };
  trustProxy?: boolean;
  storage?: StorageOptions;
  rooms?: RoomManagerOptions;
  ws?: WsRelayOptions;
  rateLimit?: RateLimitOptions;
  updatesDir?: string;
  sessionPruneIntervalMs?: number;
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

const SERVER_EN_MESSAGES: Record<string, string> = {
  "操作过于频繁，请稍后再试": "Too many requests. Please try again in a moment.",
  "请求体格式无效": "Invalid request body.",
  "服务器内部错误": "Internal server error.",
  "登录状态已失效，请重新登录": "Session expired. Please sign in again.",
  "当前服务器未启用更新分发目录": "Update distribution is not enabled on this server.",
  "无效的更新文件名": "Invalid update filename.",
  "未找到对应的更新文件": "Update file not found.",
  "请输入账号": "Please enter a username.",
  "账号长度需为 3~24 个字符": "Username must be 3–24 characters.",
  "账号仅支持英文字母、数字和下划线": "Username can only use letters, numbers, and underscores.",
  "密码长度至少为 6 位": "Password must be at least 6 characters.",
  "密码长度不能超过 128 位": "Password cannot exceed 128 characters.",
  "昵称格式无效": "Invalid nickname format.",
  "昵称长度需为 1~16 个字符": "Nickname must be 1–16 characters.",
  "该账号已被注册": "That username is already taken.",
  "账号或密码错误": "Incorrect username or password.",
  "角色 ID 格式无效": "Invalid character ID.",
  "房间名称格式无效": "Invalid room name.",
  "公开选项格式无效": "Invalid visibility setting.",
  "房间密码格式无效": "Invalid room password.",
  "房间密码不能超过 32 位": "Room password cannot exceed 32 characters.",
  "不支持的玩法模式预设": "Unsupported game mode preset.",
  "未找到该房间，请检查房间码": "Room not found. Double-check the room code.",
  "只有房主可以解散房间": "Only the host can disband this room.",
  "当前酒馆已满座，请稍后再试": "The tavern is at full capacity. Try again shortly.",
  "你创建的房间已达上限，请先关闭旧房间": "You reached the active room limit. Close an old room first.",
  "客户端版本与房主不一致，请更新客户端": "Client version doesn't match the host. Please update.",
  "房间密码错误": "Incorrect room password.",
  "该牌局已经开始，无法中途加入": "This match has already started.",
  "该牌桌已满员 (4/4)": "This table is already full (4/4).",
};

function prefersEnglish(req?: FastifyRequest): boolean {
  const al = req?.headers["accept-language"];
  if (typeof al !== "string") return false;
  const first = al.split(",")[0]?.trim().toLowerCase() ?? "";
  return first.startsWith("en");
}

function sendError(
  reply: FastifyReply,
  statusCode: number,
  error: string,
  message: string,
) {
  const localized =
    prefersEnglish(reply.request) && SERVER_EN_MESSAGES[message]
      ? SERVER_EN_MESSAGES[message]
      : message;
  return reply.code(statusCode).send({ error, message: localized });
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
  const startedAtMs = Date.now();
  const trustProxy = options.trustProxy ?? true;
  const app = Fastify({
    logger: options.logger ?? false,
    trustProxy,
    bodyLimit: 64 * 1024,
  });

  await app.register(cors, {
    origin: true,
    methods: ["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization", "Accept-Language"],
  });

  const storage = createStorage(options.storage);
  const roomManager = new RoomManager(options.rooms);
  const wsRelay = new WsRelay(app.server, roomManager, {
    trustProxy,
    ...options.ws,
  });

  const rlWindowMs = options.rateLimit?.windowMs ?? 60_000;
  const rateLimiter = new InMemoryRateLimiter({
    enabled: options.rateLimit?.enabled ?? true,
  });
  const authRateRule: RateLimitRule = {
    windowMs: rlWindowMs,
    max: options.rateLimit?.authMax ?? 25,
  };
  const roomCreateRateRule: RateLimitRule = {
    windowMs: rlWindowMs,
    max: options.rateLimit?.roomCreateMax ?? 20,
  };
  const apiRateRule: RateLimitRule = {
    windowMs: rlWindowMs,
    max: options.rateLimit?.apiMax ?? 240,
  };

  function enforceRateLimit(
    req: FastifyRequest,
    reply: FastifyReply,
    bucket: string,
    rule: RateLimitRule,
  ): boolean {
    const check = rateLimiter.consume(bucket, req.ip || "unknown", rule);
    if (!check.allowed) {
      reply.header("Retry-After", String(check.retryAfterSec));
      sendError(reply, 429, "RATE_LIMITED", "操作过于频繁，请稍后再试");
      return false;
    }
    return true;
  }

  const sessionPruneIntervalMs = options.sessionPruneIntervalMs ?? 15 * 60_000;
  let sessionPruneTimer: ReturnType<typeof setInterval> | null = null;
  if (sessionPruneIntervalMs > 0) {
    sessionPruneTimer = setInterval(() => {
      try {
        storage.pruneExpiredSessions(new Date().toISOString());
      } catch (err) {
        app.log.warn(err, "Failed to prune expired sessions");
      }
    }, sessionPruneIntervalMs);
    sessionPruneTimer.unref();
  }

  app.addHook("preHandler", async (req, reply) => {
    if (req.url.startsWith("/api/")) {
      if (!enforceRateLimit(req, reply, "api", apiRateRule)) {
        return reply;
      }
    }
  });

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
      max_rooms: roomManager.getMaxRooms(),
      ws_connections: wsRelay.getActiveConnections(),
      uptime_sec: Math.floor((Date.now() - startedAtMs) / 1000),
    };
  });

  // 1b. Zero-CDN static update distribution (/updates/manifest.json & .pck patches)
  const resolvedUpdatesDir = options.updatesDir
    ? path.resolve(options.updatesDir)
    : null;

  app.get("/updates/:filename", async (req, reply) => {
    if (!resolvedUpdatesDir) {
      return sendError(reply, 404, "NOT_FOUND", "当前服务器未启用更新分发目录");
    }
    const params = req.params as { filename?: string };
    const filename = params.filename ?? "";
    if (!SAFE_UPDATE_FILE_RE.test(filename) || filename.includes("..")) {
      return sendError(reply, 400, "INVALID_FILENAME", "无效的更新文件名");
    }

    const fullPath = path.resolve(resolvedUpdatesDir, filename);
    if (
      fullPath !== resolvedUpdatesDir &&
      !fullPath.startsWith(`${resolvedUpdatesDir}${path.sep}`)
    ) {
      return sendError(reply, 400, "INVALID_FILENAME", "无效的更新文件名");
    }

    let stat: fs.Stats;
    try {
      stat = await fs.promises.stat(fullPath);
    } catch {
      return sendError(reply, 404, "UPDATE_NOT_FOUND", "未找到对应的更新文件");
    }
    if (!stat.isFile()) {
      return sendError(reply, 404, "UPDATE_NOT_FOUND", "未找到对应的更新文件");
    }

    const ext = path.extname(filename).toLowerCase();
    const contentType =
      ext === ".json"
        ? "application/json; charset=utf-8"
        : ext === ".txt"
          ? "text/plain; charset=utf-8"
          : "application/octet-stream";

    const cacheControl =
      filename === "manifest.json"
        ? "no-cache, must-revalidate"
        : "public, max-age=31536000, immutable";

    reply.header("Content-Type", contentType);
    reply.header("Content-Length", String(stat.size));
    reply.header("Cache-Control", cacheControl);
    return reply.send(fs.createReadStream(fullPath));
  });

  // 2. Register
  app.post("/api/auth/register", async (req, reply) => {
    if (!enforceRateLimit(req, reply, "auth", authRateRule)) {
      return reply;
    }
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
    const { salt, hash } = await hashPassword(rawPassword);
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
    if (!enforceRateLimit(req, reply, "auth", authRateRule)) {
      return reply;
    }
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
      !(await verifyPassword(
        rawPassword,
        storedUser.password_salt,
        storedUser.password_hash,
      ))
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
    if (!enforceRateLimit(req, reply, "room_create", roomCreateRateRule)) {
      return reply;
    }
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

    try {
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
    } catch (err: unknown) {
      if (err instanceof RoomCapacityError) {
        return sendError(reply, err.statusCode, err.code, err.message);
      }
      throw err;
    }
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
    if (sessionPruneTimer) {
      clearInterval(sessionPruneTimer);
      sessionPruneTimer = null;
    }
    rateLimiter.close();
    wsRelay.close();
    roomManager.close();
    storage.close();
  });

  return { app, storage, roomManager, wsRelay };
}
