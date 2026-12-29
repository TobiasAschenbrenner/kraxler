import type { Writable } from "node:stream";

import type { Request, Response } from "express";
import { pinoHttp } from "pino-http";

export const createRequestLogger = (destination?: Writable) =>
  pinoHttp(
    {
      wrapSerializers: false,
      serializers: {
        req: ({ id, method }: Request) => ({ id, method }),
        res: ({ req, statusCode }: Response) => ({
          statusCode,
          // Express only knows the route template after dispatch. Never fall back to the raw URL.
          route: typeof req.route?.path === "string" ? req.route.path : "unmatched",
        }),
        err: () => ({ type: "request_error" }),
      },
    },
    destination,
  );
