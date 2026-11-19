import { createClient } from "npm:@supabase/supabase-js@2";

/** Verifikasi JWT lewat GoTrue; body tidak pernah dipercaya sebagai identitas. */
export function createCallerVerifier(url: string, anonKey: string) {
  return async (request: Request): Promise<{ id: string } | null> => {
    const authorization = request.headers.get("Authorization");
    if (!authorization) return null;
    const client = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data, error } = await client.auth.getUser();
    if (error || !data.user) return null;
    return { id: data.user.id };
  };
}
