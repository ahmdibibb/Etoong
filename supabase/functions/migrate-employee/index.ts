import bcrypt from "npm:bcryptjs@2.4.3";

import { createAdmin } from "../_shared/admin.ts";
import { createCallerVerifier } from "../_shared/auth.ts";
import { createEdge, loadDenoEnv } from "../_shared/edge.ts";
import { handler } from "./handler.ts";

Deno.serve(createEdge({
  loadEnv: loadDenoEnv,
  verifyCaller: (request) => {
    const env = loadDenoEnv();
    return createCallerVerifier(env.url, env.anonKey)(request);
  },
  handle: ({ actorId, body, env }) =>
    handler(
      { actorId, body },
      {
        admin: createAdmin(env.url, env.serviceRoleKey),
        hashPin: (pin) => bcrypt.hash(pin, 10),
      },
    ),
}));
