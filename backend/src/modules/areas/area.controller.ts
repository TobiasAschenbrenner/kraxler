import type { RequestHandler } from "express";

import { ApiError } from "../../errors/api-error.js";
import { AreaModel } from "./area.model.js";
import { parseAreaQuery, viewportFilter } from "./area.query.js";
import { serializeArea } from "./area.serializer.js";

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
