import type { AdminClient } from "./types.ts";

export async function deleteNewAuthUser(admin: AdminClient, id: string) {
  try {
    const { error } = await admin.deleteUser(id);
    if (!error) return;
  } catch {
    // Cleanup failure must not replace the original error.
  }
  console.error("employee_auth_cleanup_failed");
}
