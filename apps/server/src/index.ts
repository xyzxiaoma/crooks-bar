import path from "node:path";
import { buildApp } from "./app.js";

function envInt(name: string, fallback: number): number {
  const raw = process.env[name];
  if (raw === undefined || raw.trim() === "") return fallback;
  const parsed = Number(raw);
  return Number.isFinite(parsed) ? Math.floor(parsed) : fallback;
}

function envBool(name: string, fallback: boolean): boolean {
  const raw = process.env[name];
  if (raw === undefined || raw.trim() === "") return fallback;
  return !["0", "false", "no", "off"].includes(raw.trim().toLowerCase());
}

const PORT = envInt("PORT", 8080);
const HOST = process.env.HOST ?? "0.0.0.0";
const DB_PATH =
  process.env.DB_PATH ??
  path.resolve(process.cwd(), "data", "crooks-bar.sqlite");
const UPDATES_DIR =
  process.env.UPDATES_DIR ?? path.resolve(process.cwd(), "updates");
const LOG_LEVEL = process.env.LOG_LEVEL ?? "info";
const TRUST_PROXY = envBool("TRUST_PROXY", true);
const RATE_LIMIT_ENABLED = envBool("RATE_LIMIT_ENABLED", true);
const MAX_ROOMS = envInt("MAX_ROOMS", 200);
const MAX_HOSTED_ROOMS_PER_USER = envInt("MAX_HOSTED_ROOMS_PER_USER", 2);
const MAX_WS_CONNECTIONS = envInt("MAX_WS_CONNECTIONS", 1000);
const MAX_WS_PER_IP = envInt("MAX_WS_PER_IP", 24);

async function main(): Promise<void> {
  const { app, storage } = await buildApp({
    logger: { level: LOG_LEVEL },
    trustProxy: TRUST_PROXY,
    storage: { dbPath: DB_PATH, driver: "auto" },
    updatesDir: UPDATES_DIR,
    rooms: {
      maxRooms: MAX_ROOMS,
      maxHostedRoomsPerUser: MAX_HOSTED_ROOMS_PER_USER,
    },
    ws: {
      maxConnections: MAX_WS_CONNECTIONS,
      maxConnectionsPerIp: MAX_WS_PER_IP,
      trustProxy: TRUST_PROXY,
    },
    rateLimit: {
      enabled: RATE_LIMIT_ENABLED,
      authMax: envInt("RATE_LIMIT_AUTH_MAX", 25),
      roomCreateMax: envInt("RATE_LIMIT_ROOM_CREATE_MAX", 20),
      apiMax: envInt("RATE_LIMIT_API_MAX", 240),
    },
  });

  const shutdown = async (signal: string) => {
    app.log.info({ signal }, "Shutting down Crook's Bar server...");
    try {
      await app.close();
      process.exit(0);
    } catch (err) {
      app.log.error(err, "Error during shutdown");
      process.exit(1);
    }
  };

  process.on("SIGINT", () => {
    void shutdown("SIGINT");
  });
  process.on("SIGTERM", () => {
    void shutdown("SIGTERM");
  });

  const address = await app.listen({ port: PORT, host: HOST });
  app.log.info(
    {
      address,
      storageDriver: storage.driver,
      dbPath: DB_PATH,
      updatesDir: UPDATES_DIR,
      maxRooms: MAX_ROOMS,
      maxWsConnections: MAX_WS_CONNECTIONS,
    },
    "Crook's Bar multiplayer server listening",
  );
}

main().catch((err) => {
  console.error("Failed to start server:", err);
  process.exit(1);
});
