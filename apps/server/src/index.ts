import path from "node:path";
import { buildApp } from "./app.js";

const PORT = Number(process.env.PORT ?? 8080);
const HOST = process.env.HOST ?? "0.0.0.0";
const DB_PATH =
  process.env.DB_PATH ??
  path.resolve(process.cwd(), "data", "crooks-bar.sqlite");
const LOG_LEVEL = process.env.LOG_LEVEL ?? "info";

async function main(): Promise<void> {
  const { app, storage } = await buildApp({
    logger: { level: LOG_LEVEL },
    storage: { dbPath: DB_PATH, driver: "auto" },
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
    { address, storageDriver: storage.driver, dbPath: DB_PATH },
    "Crook's Bar multiplayer server listening",
  );
}

main().catch((err) => {
  console.error("Failed to start server:", err);
  process.exit(1);
});
