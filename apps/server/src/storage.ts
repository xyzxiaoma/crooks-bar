import crypto from "node:crypto";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import type { PublicUser, StoredSession, StoredUser } from "./types.js";

const require = createRequire(import.meta.url);

export class UsernameTakenError extends Error {
  readonly code = "USERNAME_TAKEN";
  constructor(message = "该账号已被注册") {
    super(message);
    this.name = "UsernameTakenError";
  }
}

export interface StorageOptions {
  dbPath?: string;
  driver?: "auto" | "sqlite" | "json";
}

export interface Storage {
  readonly driver: "sqlite" | "json";
  createUser(user: StoredUser): void;
  getUserById(id: string): StoredUser | null;
  getUserByUsernameLower(usernameLower: string): StoredUser | null;
  updateUserProfile(
    id: string,
    patch: { nickname?: string; preferred_char_id?: string; updated_at: string },
  ): StoredUser | null;
  createSession(session: StoredSession): void;
  getSession(token: string): StoredSession | null;
  deleteSession(token: string): boolean;
  pruneExpiredSessions(nowIso: string): number;
  close(): void;
}

export async function hashPassword(
  password: string,
): Promise<{ salt: string; hash: string }> {
  const salt = crypto.randomBytes(16).toString("hex");
  const derived = await new Promise<Buffer>((resolve, reject) => {
    crypto.scrypt(password, salt, 64, (err, key) => {
      if (err) reject(err);
      else resolve(key);
    });
  });
  return { salt, hash: derived.toString("hex") };
}

export async function verifyPassword(
  password: string,
  salt: string,
  expectedHash: string,
): Promise<boolean> {
  const derived = await new Promise<Buffer>((resolve, reject) => {
    crypto.scrypt(password, salt, 64, (err, key) => {
      if (err) reject(err);
      else resolve(key);
    });
  });
  const expected = Buffer.from(expectedHash, "hex");
  if (derived.length !== expected.length) {
    return false;
  }
  return crypto.timingSafeEqual(derived, expected);
}

export function generateSessionToken(): string {
  return crypto.randomBytes(32).toString("hex");
}

export function generateUserId(): string {
  return `u_${crypto.randomBytes(8).toString("hex")}`;
}

export function generateUserTag(): string {
  return String(crypto.randomInt(1000, 10000));
}

export function toPublicUser(user: StoredUser): PublicUser {
  return {
    id: user.id,
    username: user.username,
    nickname: user.nickname,
    tag: user.tag,
    preferred_char_id: user.preferred_char_id,
  };
}

interface SqliteRunResult {
  changes?: number | bigint;
}

interface SqliteStatementLike {
  run(...params: unknown[]): SqliteRunResult;
  get(...params: unknown[]): Record<string, unknown> | undefined;
  all(...params: unknown[]): Array<Record<string, unknown>>;
}

interface SqliteDatabaseLike {
  exec(sql: string): void;
  prepare(sql: string): SqliteStatementLike;
  close(): void;
}

interface NodeSqliteModule {
  DatabaseSync: new (location: string) => SqliteDatabaseLike;
}

function loadNodeSqlite(): NodeSqliteModule | null {
  try {
    const mod = require("node:sqlite") as NodeSqliteModule;
    if (mod && typeof mod.DatabaseSync === "function") {
      return mod;
    }
    return null;
  } catch {
    return null;
  }
}

function rowToStoredUser(row: Record<string, unknown> | undefined): StoredUser | null {
  if (!row) return null;
  return {
    id: String(row.id),
    username: String(row.username),
    username_lower: String(row.username_lower),
    nickname: String(row.nickname),
    tag: String(row.tag),
    preferred_char_id: String(row.preferred_char_id),
    password_hash: String(row.password_hash),
    password_salt: String(row.password_salt),
    created_at: String(row.created_at),
    updated_at: String(row.updated_at),
  };
}

function rowToStoredSession(
  row: Record<string, unknown> | undefined,
): StoredSession | null {
  if (!row) return null;
  return {
    token: String(row.token),
    user_id: String(row.user_id),
    created_at: String(row.created_at),
    expires_at: String(row.expires_at),
  };
}

class SqliteStorage implements Storage {
  readonly driver = "sqlite" as const;
  private readonly db: SqliteDatabaseLike;

  constructor(sqliteMod: NodeSqliteModule, dbPath: string) {
    if (dbPath !== ":memory:") {
      fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    }
    this.db = new sqliteMod.DatabaseSync(dbPath);
    if (dbPath !== ":memory:") {
      this.db.exec("PRAGMA journal_mode = WAL;");
      this.db.exec("PRAGMA synchronous = NORMAL;");
    }
    this.db.exec("PRAGMA busy_timeout = 5000;");
    this.db.exec("PRAGMA temp_store = MEMORY;");
    this.db.exec("PRAGMA foreign_keys = ON;");
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        username TEXT NOT NULL,
        username_lower TEXT NOT NULL UNIQUE,
        nickname TEXT NOT NULL,
        tag TEXT NOT NULL,
        preferred_char_id TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS sessions (
        token TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      );

      CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
      CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at);
    `);
  }

  createUser(user: StoredUser): void {
    try {
      this.db
        .prepare(
          `INSERT INTO users (
            id, username, username_lower, nickname, tag,
            preferred_char_id, password_hash, password_salt, created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        )
        .run(
          user.id,
          user.username,
          user.username_lower,
          user.nickname,
          user.tag,
          user.preferred_char_id,
          user.password_hash,
          user.password_salt,
          user.created_at,
          user.updated_at,
        );
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      if (msg.includes("UNIQUE") || msg.includes("constraint")) {
        throw new UsernameTakenError();
      }
      throw err;
    }
  }

  getUserById(id: string): StoredUser | null {
    const row = this.db.prepare("SELECT * FROM users WHERE id = ?").get(id);
    return rowToStoredUser(row);
  }

  getUserByUsernameLower(usernameLower: string): StoredUser | null {
    const row = this.db
      .prepare("SELECT * FROM users WHERE username_lower = ?")
      .get(usernameLower);
    return rowToStoredUser(row);
  }

  updateUserProfile(
    id: string,
    patch: { nickname?: string; preferred_char_id?: string; updated_at: string },
  ): StoredUser | null {
    const existing = this.getUserById(id);
    if (!existing) return null;
    const nextNickname = patch.nickname ?? existing.nickname;
    const nextCharId = patch.preferred_char_id ?? existing.preferred_char_id;
    this.db
      .prepare(
        "UPDATE users SET nickname = ?, preferred_char_id = ?, updated_at = ? WHERE id = ?",
      )
      .run(nextNickname, nextCharId, patch.updated_at, id);
    return this.getUserById(id);
  }

  createSession(session: StoredSession): void {
    this.db
      .prepare(
        "INSERT INTO sessions (token, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)",
      )
      .run(session.token, session.user_id, session.created_at, session.expires_at);
  }

  getSession(token: string): StoredSession | null {
    const row = this.db
      .prepare("SELECT * FROM sessions WHERE token = ?")
      .get(token);
    return rowToStoredSession(row);
  }

  deleteSession(token: string): boolean {
    const result = this.db
      .prepare("DELETE FROM sessions WHERE token = ?")
      .run(token);
    return Number(result.changes ?? 0) > 0;
  }

  pruneExpiredSessions(nowIso: string): number {
    const result = this.db
      .prepare("DELETE FROM sessions WHERE expires_at <= ?")
      .run(nowIso);
    return Number(result.changes ?? 0);
  }

  close(): void {
    this.db.close();
  }
}

interface JsonSnapshot {
  users: StoredUser[];
  sessions: StoredSession[];
}

class JsonFileStorage implements Storage {
  readonly driver = "json" as const;
  private readonly filePath: string | null;
  private readonly usersById = new Map<string, StoredUser>();
  private readonly usersByLower = new Map<string, StoredUser>();
  private readonly sessions = new Map<string, StoredSession>();

  constructor(dbPath: string) {
    if (dbPath === ":memory:") {
      this.filePath = null;
      return;
    }
    this.filePath = dbPath.endsWith(".json") ? dbPath : `${dbPath}.json`;
    fs.mkdirSync(path.dirname(this.filePath), { recursive: true });
    this.loadFromDisk();
  }

  private loadFromDisk(): void {
    if (!this.filePath || !fs.existsSync(this.filePath)) {
      return;
    }
    const raw = fs.readFileSync(this.filePath, "utf8");
    if (!raw.trim()) return;
    const parsed = JSON.parse(raw) as Partial<JsonSnapshot>;
    for (const user of parsed.users ?? []) {
      this.usersById.set(user.id, user);
      this.usersByLower.set(user.username_lower, user);
    }
    for (const session of parsed.sessions ?? []) {
      this.sessions.set(session.token, session);
    }
  }

  private persist(): void {
    if (!this.filePath) return;
    const payload: JsonSnapshot = {
      users: Array.from(this.usersById.values()),
      sessions: Array.from(this.sessions.values()),
    };
    const tmpPath = `${this.filePath}.${process.pid}.${crypto.randomBytes(4).toString("hex")}.tmp`;
    fs.writeFileSync(tmpPath, JSON.stringify(payload, null, 2), "utf8");
    fs.renameSync(tmpPath, this.filePath);
  }

  createUser(user: StoredUser): void {
    if (this.usersByLower.has(user.username_lower)) {
      throw new UsernameTakenError();
    }
    const copy: StoredUser = { ...user };
    this.usersById.set(copy.id, copy);
    this.usersByLower.set(copy.username_lower, copy);
    this.persist();
  }

  getUserById(id: string): StoredUser | null {
    const found = this.usersById.get(id);
    return found ? { ...found } : null;
  }

  getUserByUsernameLower(usernameLower: string): StoredUser | null {
    const found = this.usersByLower.get(usernameLower);
    return found ? { ...found } : null;
  }

  updateUserProfile(
    id: string,
    patch: { nickname?: string; preferred_char_id?: string; updated_at: string },
  ): StoredUser | null {
    const existing = this.usersById.get(id);
    if (!existing) return null;
    const updated: StoredUser = {
      ...existing,
      nickname: patch.nickname ?? existing.nickname,
      preferred_char_id: patch.preferred_char_id ?? existing.preferred_char_id,
      updated_at: patch.updated_at,
    };
    this.usersById.set(id, updated);
    this.usersByLower.set(updated.username_lower, updated);
    this.persist();
    return { ...updated };
  }

  createSession(session: StoredSession): void {
    this.sessions.set(session.token, { ...session });
    this.persist();
  }

  getSession(token: string): StoredSession | null {
    const found = this.sessions.get(token);
    return found ? { ...found } : null;
  }

  deleteSession(token: string): boolean {
    const deleted = this.sessions.delete(token);
    if (deleted) {
      this.persist();
    }
    return deleted;
  }

  pruneExpiredSessions(nowIso: string): number {
    let removed = 0;
    for (const [token, session] of this.sessions.entries()) {
      if (session.expires_at <= nowIso) {
        this.sessions.delete(token);
        removed += 1;
      }
    }
    if (removed > 0) {
      this.persist();
    }
    return removed;
  }

  close(): void {
    // Nothing to release for JSON file storage.
  }
}

export function createStorage(options: StorageOptions = {}): Storage {
  const dbPath = options.dbPath ?? ":memory:";
  const driver = options.driver ?? "auto";

  if (driver === "json") {
    return new JsonFileStorage(dbPath);
  }

  const sqliteMod = loadNodeSqlite();
  if (sqliteMod) {
    return new SqliteStorage(sqliteMod, dbPath);
  }

  if (driver === "sqlite") {
    throw new Error("node:sqlite is unavailable in this Node.js runtime");
  }

  return new JsonFileStorage(dbPath);
}
