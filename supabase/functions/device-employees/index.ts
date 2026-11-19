import { createAdmin } from "../_shared/admin.ts";
import { createPublicEdge, loadDenoEnv } from "../_shared/edge.ts";
import { handler } from "./handler.ts";

Deno.serve(createPublicEdge({
  loadEnv: loadDenoEnv,
  handle: ({ body, env }) =>
    handler({ body }, { admin: createAdmin(env.url, env.serviceRoleKey) }),
}));