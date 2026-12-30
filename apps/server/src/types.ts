import type { WebSocket } from "ws";

export const SERVER_VERSION = "0.2.0";
export const DEFAULT_CHAR_ID = "deadpan-shiba";
export const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000; // 30 days
export const MAX_ROOM_PLAYERS = 4;

export type RoomPreset = "standard" | "blitz" | "chaos";
export type RoomStatus = "lobby" | "playing";
export type PeerRole = "host" | "client";

export const VALID_ROOM_PRESETS: ReadonlySet<string> = new Set<RoomPreset>([
  "standard",
  "blitz",
  "chaos",
]);

export interface PublicUser {
  id: string;
  username: string;
  nickname: string;
  tag: string;
  preferred_char_id: string;
}

export interface StoredUser extends PublicUser {
  username_lower: string;
  password_hash: string;
  password_salt: string;
  created_at: string;
  updated_at: string;
}

export interface StoredSession {
  token: string;
  user_id: string;
  created_at: string;
  expires_at: string;
}

export interface ServerStats {
  online_users: number;
  active_rooms: number;
}

export interface RoomSummary {
  code: string;
  name: string;
  host_user_id: string;
  host_nickname: string;
  is_public: boolean;
  has_password: boolean;
  preset: RoomPreset;
  status: RoomStatus;
  player_count: number;
  max_players: number;
  created_at: string;
}

export interface PeerInfo {
  user_id: string;
  nickname: string;
  tag: string;
  role: PeerRole;
}

export interface RoomWsTicket {
  token: string;
  room_code: string;
  user_id: string;
  nickname: string;
  tag: string;
  role: PeerRole;
  is_reconnect: boolean;
  created_at_ms: number;
}

export interface ConnectedPeer extends PeerInfo {
  ws: WebSocket;
  last_seen_ms: number;
  superseded: boolean;
}

export interface RoomRecord {
  code: string;
  name: string;
  host_user_id: string;
  host_nickname: string;
  is_public: boolean;
  password: string;
  preset: RoomPreset;
  rules: Record<string, unknown>;
  protocol_version: string;
  status: RoomStatus;
  max_players: number;
  reported_player_count: number | null;
  created_at: string;
  created_at_ms: number;
  host_ever_connected: boolean;
  last_activity_ms: number;
  alive_mask: number;
  spectator_voice_isolation: boolean;
  seat_user_ids: [string, string, string, string];
  members: Map<string, PeerInfo>;
  reconnect_tokens: Map<string, string>;
  ws_tokens: Map<string, RoomWsTicket>;
  peers: Map<string, ConnectedPeer>;
}

export interface RelayEnvelope {
  t: string;
  to?: string;
  from?: string;
  seq?: number;
  p?: Record<string, unknown>;
}

export interface RoomMetaUpdatePayload {
  status?: RoomStatus;
  player_count?: number;
  preset?: RoomPreset;
  alive_mask?: number;
  spectator_voice_isolation?: boolean;
  seat_user_ids?: string[];
}

export interface ApiErrorBody {
  error: string;
  message: string;
}
