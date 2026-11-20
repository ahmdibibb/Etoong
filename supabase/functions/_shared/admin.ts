import { createClient } from "npm:@supabase/supabase-js@2";

import type { AdminClient, AnonClient } from "./types.ts";

export function createAdmin(url: string, serviceRoleKey: string): AdminClient {
  const client = createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  return {
    rpc: async (name, params) => await client.rpc(name, params),
    createUser: (input) => client.auth.admin.createUser(input),
    deleteUser: (id) => client.auth.admin.deleteUser(id),
    updateUserById: (id, attrs) => client.auth.admin.updateUserById(id, attrs),
    generateLink: (email) =>
      client.auth.admin.generateLink({ type: "magiclink", email }),
  };
}

/** Klien anon tanpa penyimpanan sesi; hanya untuk `verifyOtp` di server. */
export function createAnon(url: string, anonKey: string): AnonClient {
  const client = createClient(url, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  return {
    verifyOtp: (tokenHash) =>
      client.auth.verifyOtp({ type: "magiclink", token_hash: tokenHash }),
  };
}
