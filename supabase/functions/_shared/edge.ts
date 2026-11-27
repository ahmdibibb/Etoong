import {
  corsHeaders,
  fail,
  readBody,
  toResponse,
  type EdgeResponse,
} from "./http.ts";

export type EdgeEnv = { url: string; serviceRoleKey: string; anonKey: string };

/** Hanya dipanggil dari index Deno; test Node memakai env palsu. */
export function loadDenoEnv(): EdgeEnv {
  const url = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !serviceRoleKey || !anonKey) {
    throw new Error("Konfigurasi Supabase tidak lengkap");
  }
  return { url, serviceRoleKey, anonKey };
}

export type EdgeConfig = {
  loadEnv: () => EdgeEnv;
  verifyCaller: (request: Request) => Promise<{ id: string } | null>;
  handle: (input: {
    actorId: string;
    body: Record<string, unknown>;
    env: EdgeEnv;
  }) => Promise<EdgeResponse>;
};

/** Pintu masuk bersama: OPTIONS, metode, env, JWT, galat tak tertangani. */
export function createEdge(config: EdgeConfig) {
  return async (request: Request): Promise<Response> => {
    if (request.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders });
    }
    if (request.method !== "POST") return fail(405, "Metode tidak diizinkan");

    try {
      const env = config.loadEnv();
      const caller = await config.verifyCaller(request);
      if (!caller) return fail(401, "Tidak terautentikasi");

      const body = await readBody(request);
      return toResponse(await config.handle({ actorId: caller.id, body, env }));
    } catch (error) {
      console.error(
        "edge_unhandled",
        error instanceof Error ? error.name : "unknown",
      );
      return fail(500, "Terjadi kesalahan server");
    }
  };
}

export type PublicEdgeConfig = {
  loadEnv: () => EdgeEnv;
  deferBody?: boolean;
  handle: (input: {
    body: Record<string, unknown>;
    env: EdgeEnv;
    request: Request;
  }) => Promise<EdgeResponse>;
};

/** Untuk fungsi publik tanpa JWT (masuk perangkat). */
export function createPublicEdge(config: PublicEdgeConfig) {
  return async (request: Request): Promise<Response> => {
    if (request.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders });
    }
    if (request.method !== "POST") return fail(405, "Metode tidak diizinkan");

    try {
      const env = config.loadEnv();
      const body = config.deferBody ? {} : await readBody(request);
      const result = await config.handle({ body, env, request });
      const response = toResponse(result);
      response.headers.set("cache-control", "no-store");
      if (result.status === 429 && typeof result.body.retry_after === "number") {
        response.headers.set("retry-after", String(result.body.retry_after));
      }
      return response;
    } catch (error) {
      console.error(
        "edge_unhandled",
        error instanceof Error ? error.name : "unknown",
      );
      return fail(500, "Terjadi kesalahan server");
    }
  };
}
