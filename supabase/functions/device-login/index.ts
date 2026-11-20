import { createAdmin, createAnon } from "../_shared/admin.ts";
import { createPublicEdge, loadDenoEnv } from "../_shared/edge.ts";
import { handler } from "./handler.ts";

Deno.serve(createPublicEdge({
  loadEnv: loadDenoEnv,
  handle: ({ body, env, request }) =>
    handler(
      { body, request },
      {
        admin: createAdmin(env.url, env.serviceRoleKey),
        anon: createAnon(env.url, env.anonKey),
      },
    ),
}));