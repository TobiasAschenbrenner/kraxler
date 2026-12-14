import { Router } from "express";

import { listMapRoutes } from "./map-routes.js";
import { getRouteById, listRoutesForArea } from "./route.controller.js";

export const routeRouter = Router();

routeRouter.get("/map-routes", listMapRoutes);
routeRouter.get("/areas/:areaId/routes", listRoutesForArea);
routeRouter.get("/routes/:routeId", getRouteById);
