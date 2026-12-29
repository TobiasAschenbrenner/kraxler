import type { RequestHandler } from "express";
import { isValidObjectId, Types } from "mongoose";
import { z } from "zod";

import { withPrivateWrite } from "../deletion/account-deletion.js";
import { ApiError } from "../../errors/api-error.js";
import { climbingAreasByRouteAreaId } from "../areas/area-hierarchy.js";
import { RouteModel } from "../routes/route.model.js";
import { serializeRoute } from "../routes/route.serializer.js";
import { PersonalRouteModel } from "./personal-route.model.js";

const personalRouteStateSchema = z
  .object({
    isSaved: z.boolean(),
    isTicked: z.boolean(),
  })
  .strict();

const authenticatedUserId = (locals: Record<string, unknown>): string => {
  const userId = locals.authenticatedUserId;

  if (typeof userId !== "string" || userId.length === 0) {
    throw new ApiError(
      500,
      "missing_authenticated_user",
      "The authenticated user was not attached to the request.",
    );
  }

  return userId;
};

const routeObjectId = (routeId: unknown): Types.ObjectId => {
  if (typeof routeId !== "string" || !isValidObjectId(routeId)) {
    throw new ApiError(400, "invalid_route_id", "routeId must be a valid ID.");
  }

  return new Types.ObjectId(routeId);
};

const serializeState = (
  routeId: Types.ObjectId,
  isSaved: boolean,
  tickedAt?: Date,
) => ({
  routeId: routeId.toString(),
  isSaved,
  isTicked: tickedAt !== undefined,
  ...(tickedAt === undefined ? {} : { tickedAt: tickedAt.toISOString() }),
});

export const listPersonalRoutes: RequestHandler = async (
  _request,
  response,
  next,
) => {
  try {
    const userId = authenticatedUserId(response.locals);
    const personalRoutes = await PersonalRouteModel.find({ userId })
      .sort({ updatedAt: -1 })
      .lean()
      .exec();
    const routes = await RouteModel.find({
      _id: { $in: personalRoutes.map(({ routeId }) => routeId) },
    })
      .lean()
      .exec();
    const routesById = new Map(
      routes.map((route) => [route._id.toString(), route]),
    );
    const climbingAreasById = await climbingAreasByRouteAreaId(
      routes.map(({ areaId }) => areaId),
    );

    const data = personalRoutes.flatMap((personalRoute) => {
      const route = routesById.get(personalRoute.routeId.toString());

      if (route === undefined) {
        return [];
      }

      return [
        {
          route: serializeRoute(route),
          areaName: climbingAreasById.get(route.areaId.toString())?.name,
          climbingAreaId: climbingAreasById.get(route.areaId.toString())?.id,
          ...serializeState(
            personalRoute.routeId,
            personalRoute.isSaved,
            personalRoute.tickedAt,
          ),
        },
      ];
    });

    response.json({ data, meta: { count: data.length } });
  } catch (error) {
    next(error);
  }
};

export const getPersonalRouteState: RequestHandler = async (
  request,
  response,
  next,
) => {
  try {
    const userId = authenticatedUserId(response.locals);
    const routeId = routeObjectId(request.params.routeId);
    const personalRoute = await PersonalRouteModel.findOne({ userId, routeId })
      .lean()
      .exec();

    response.json({
      data: serializeState(
        routeId,
        personalRoute?.isSaved ?? false,
        personalRoute?.tickedAt,
      ),
    });
  } catch (error) {
    next(error);
  }
};

export const putPersonalRouteState: RequestHandler = async (
  request,
  response,
  next,
) => {
  try {
    const userId = authenticatedUserId(response.locals);
    const routeId = routeObjectId(request.params.routeId);
    const parsedState = personalRouteStateSchema.safeParse(request.body);

    if (!parsedState.success) {
      next(
        new ApiError(
          400,
          "invalid_personal_route_state",
          "isSaved and isTicked must both be boolean values.",
        ),
      );
      return;
    }

    const routeExists = await RouteModel.exists({ _id: routeId });

    if (!routeExists) {
      next(
        new ApiError(
          404,
          "climbing_route_not_found",
          "The climbing route was not found.",
        ),
      );
      return;
    }

    const { isSaved, isTicked } = parsedState.data;

    const data = await withPrivateWrite(userId, async () => {
      const key = { userId, routeId };
      if (!isSaved && !isTicked) {
        await PersonalRouteModel.deleteOne(key).exec();
        return serializeState(routeId, false);
      }

      // Set the date only once, even when two devices submit the first tick together.
      const state = await PersonalRouteModel.findOneAndUpdate(
        key,
        [{
          $set: {
            isSaved,
            createdAt: { $ifNull: ["$createdAt", "$$NOW"] },
            tickedAt: isTicked ? { $ifNull: ["$tickedAt", "$$NOW"] } : "$$REMOVE",
          },
        }],
        { updatePipeline: true, upsert: true, returnDocument: "after" },
      ).lean().exec();
      return serializeState(routeId, state.isSaved, state.tickedAt);
    });
    response.json({ data });
  } catch (error) {
    next(error);
  }
};
