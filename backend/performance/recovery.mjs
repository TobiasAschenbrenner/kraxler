import { execFile } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { isDeepStrictEqual, promisify } from "node:util";
import { Types } from "mongoose";
import { AreaModel } from "../dist/modules/areas/area.model.js";
import { RouteModel } from "../dist/modules/routes/route.model.js";
import { connectToDatabase, disconnectFromDatabase } from "../dist/database/mongo.js";

async function readCatalogue() {
  const areas = await AreaModel.find().sort({ _id: 1 }).lean();
  const routes = await RouteModel.find().sort({ _id: 1 }).lean();
  return { areas, routes };
}

// Exercise the real importer's pre-change file. All writes stay in the disposable server.
export async function rehearseRestore(mongo) {
  const before = await readCatalogue();
  const dir = await mkdtemp(join(tmpdir(), "kraxler-restore-"));
  try {
    const file = join(dir, "change.json");
    const backup = join(dir, "before.json");
    const areaId = new Types.ObjectId();
    const location = { type: "Point", coordinates: [11, 49] };
    await writeFile(file, JSON.stringify({
      formatVersion: 1,
      areas: [{ _id: areaId, name: "Recovery drill", type: "climbingArea", location }],
      routes: [{
        _id: new Types.ObjectId(), areaId, name: "Test route", location, styles: [],
        discipline: "sport", grade: { system: "uiaa", value: "1", rank: 1 },
      }],
    }));
    await promisify(execFile)(process.execPath, [
      "dist/database/import-climbing-sample.js", "--apply", "--data", file, "--backup", backup,
    ], {
      env: { MONGODB_URI: mongo.getUri("kraxler_perf"), DOTENV_CONFIG_PATH: join(dir, ".env") },
    });
    if (!await AreaModel.exists({ _id: areaId })) throw new Error("Test change did not apply.");

    const snapshot = JSON.parse(await readFile(backup, "utf8"));
    await disconnectFromDatabase();
    await connectToDatabase(mongo.getUri("kraxler_restored"));
    await Promise.all([AreaModel.createIndexes(), RouteModel.createIndexes()]);
    await AreaModel.insertMany(snapshot.areas);
    await RouteModel.insertMany(snapshot.routes);
    if (!isDeepStrictEqual(before, await readCatalogue())) throw new Error("Restored catalogue differs.");
    console.info("Restore verified. All area and route documents match the pre-import state.");
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
}
