import type { RequestHandler } from "express";

import { ApiError } from "../../errors/api-error.js";
import { climbingAreasByRouteAreaId, findAreaAndDescendantIds } from "../areas/area-hierarchy.js";
import { AreaModel } from "../areas/area.model.js";
import { parseAreaQuery, viewportFilter } from "../areas/area.query.js";
import { RouteModel } from "./route.model.js";
import { serializeRoute } from "./route.serializer.js";

// One batch for the map. Route descriptions and topo media load only on demand.
export const listMapRoutes: RequestHandler = async (request, response) => {
  const query = parseAreaQuery(request.query);
  if (!query.success) {
    throw new ApiError(400, "invalid_bounding_box", "A valid bbox is required.");
  }

  const viewport = viewportFilter(query.boundingBox);
  const roots = await AreaModel.find({ ...viewport, type: "climbingArea" })
    .select("_id")
    .lean()
    .exec();
  const ids = await findAreaAndDescendantIds(roots.map((area) => area._id));

  // Include all routes belonging to visible crags for filtering, and any route
  // inside the viewport whose crag centre lies outside it.
  const routes = await RouteModel.find({
    $or: [viewport, { areaId: { $in: ids } }],
  })
    .select("areaId name location locationPrecision discipline grade styles lengthMeters pitches")
    .sort({ _id: 1 })
    .lean()
    .exec();
  const parents = await climbingAreasByRouteAreaId(routes.map((route) => route.areaId));
  const data = routes.flatMap((route) => {
    const parent = parents.get(route.areaId.toString());
    if (!parent) return [];
    return [{ climbingAreaId: parent.id, route: serializeRoute(route) }];
  });
  response.json({ data, meta: { count: data.length } });
};
