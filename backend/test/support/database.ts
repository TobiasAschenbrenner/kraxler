import { MongoMemoryServer } from "mongodb-memory-server-core";
import { afterAll, beforeAll } from "vitest";

import { connectToDatabase, disconnectFromDatabase } from "../../src/database/mongo.js";

export const startTestDatabase = () =>
  MongoMemoryServer.create({ binary: { version: "8.2.6" } });

interface IndexedModel {
  syncIndexes(): Promise<unknown>;
}

export function useTestDatabase(...models: IndexedModel[]) {
  let database: MongoMemoryServer | undefined;

  beforeAll(async () => {
    database = await startTestDatabase();
    await connectToDatabase(database.getUri());
    await Promise.all(models.map((model) => model.syncIndexes()));
  }, 120_000);

  afterAll(async () => {
    try {
      await disconnectFromDatabase();
    } finally {
      await database?.stop();
    }
  });
}
