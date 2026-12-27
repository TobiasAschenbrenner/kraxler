import "dotenv/config";

import { app } from "./app.js";
import { firebaseIdentityDeletion } from "./auth/identity-deletion.js";
import { reconcileDeletions } from "./modules/deletion/account-deletion.js";
import { createAvatarStorage } from "./modules/profile/avatar-storage.js";
import { environment } from "./config/environment.js";
import {
  connectToDatabase,
  disconnectFromDatabase,
} from "./database/mongo.js";

const startServer = async (): Promise<void> => {
  const server = app.listen(environment.port, () => {
    console.info(`Kraxler API listening on port ${environment.port}.`);
  });

  let shutdownStarted = false;
  const avatars = createAvatarStorage();
  let cleanupTimer: NodeJS.Timeout | undefined;
  const reconcile = async () => {
    try {
      await reconcileDeletions(firebaseIdentityDeletion, avatars);
    } catch {
      console.warn("Account cleanup could not run. Will retry.");
    }
    if (!shutdownStarted) cleanupTimer = setTimeout(reconcile, 15_000).unref();
  };

  const shutDown = (signal: NodeJS.Signals): void => {
    if (shutdownStarted) {
      return;
    }

    shutdownStarted = true;
    clearTimeout(cleanupTimer);
    console.info(`${signal} received. Closing the Kraxler API.`);

    server.close((error) => {
      void disconnectFromDatabase().finally(() => {
        if (error) {
          console.error("The HTTP server could not close cleanly.", error);
          process.exitCode = 1;
          return;
        }

        process.exitCode = 0;
      });
    });
  };

  process.on("SIGINT", shutDown);
  process.on("SIGTERM", shutDown);

  try {
    await connectToDatabase(environment.mongoDbUri);
    void reconcile();
  } catch (error) {
    server.close();
    await disconnectFromDatabase();
    throw error;
  }
};

startServer().catch((error: unknown) => {
  console.error("The Kraxler API could not start.", error);
  process.exitCode = 1;
});
