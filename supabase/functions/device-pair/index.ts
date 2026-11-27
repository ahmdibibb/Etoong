import { createAdmin } from "../_shared/admin.ts";
import { createPublicEdge, loadDenoEnv } from "../_shared/edge.ts";
import { handler } from "./handler.ts";

Deno.serve(createPublicEdge({
  loadEnv: loadDenoEnv,
  deferBody: true,
  handle: ({ env, request }) =>
    handler({ request }, { admin: createAdmin(env.url, env.serviceRoleKey) }),
}));
