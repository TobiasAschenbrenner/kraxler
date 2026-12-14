import { serializeArea } from "./area.serializer.js";
import type { RequestHandler } from "express";

import { ApiError } from "../../errors/api-error.js";
import { AreaModel } from "./area.model.js";
import { parseAreaQuery, type BoundingBox } from "./area.query.js";

const viewportFilter = ([west, south, east, north]: BoundingBox) => {
  // A spherical polygon can select the opposite hemisphere or degenerate
  // at the poles. Use literal coordinate limits for world-scale views.
  if (east - west >= 180 || south === -90 || north === 90) {
    return {
      "location.coordinates.0": { $gte: west, $lte: east },
      "location.coordinates.1": { $gte: south, $lte: north },
    };
  }

  return {
    location: {
      $geoWithin: {
        $geometry: {
          type: "Polygon",
          coordinates: [[
            [west, south],
            [east, south],
            [east, north],
            [west, north],
            [west, south],
          ]],
        },
      },
    },
  };
};

export const listAreasInBoundingBox: RequestHandler = async (
  request,
  response,
  next,
) => {
  const query = parseAreaQuery(request.query);

  if (!query.success) {
    next(
      new ApiError(
        400,
        "invalid_bounding_box",
        "bbox must contain valid west,south,east,north coordinates.",
      ),
    );
    return;
  }

  try {
    const areas = await AreaModel.find(viewportFilter(query.boundingBox))
      .select({ name: 1, type: 1, location: 1 })
      .sort({ name: 1 })
      .lean()
      .exec();

    response.json({
      data: areas.map(serializeArea),
      meta: {
        count: areas.length,
      },
    });
  } catch (error) {
    next(error);
  }
};
