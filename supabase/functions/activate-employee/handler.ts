import { mapDbError } from "../_shared/errors.ts";
import { isUuid, type EdgeResponse } from "../_shared/http.ts";
import { record, type HandlerDeps, type HandlerInput } from "../_shared/types.ts";

export async function handler(
  { actorId, body }: HandlerInput,
  deps: HandlerDeps,
): Promise<EdgeResponse> {
  const storeId = body.store_id;
  const employeeId = body.employee_id;
  if (!isUuid(storeId) || !isUuid(employeeId)) {
    return { status: 400, body: { error: "store_id atau employee_id tidak valid" } };
  }

  const rpc = await deps.admin.rpc("activate_employee_account", {
    p_actor: actorId,
    p_employee_id: employeeId,
    p_store_id: storeId,
  });
  if (rpc.error) return mapDbError(rpc.error, "Gagal mengaktifkan karyawan");

  const userId = record(rpc.data).user_id;
  if (typeof userId === "string") {
    const unbanned = await deps.admin.updateUserById(userId, {
      ban_duration: "none",
    });
    if (unbanned.error) {
      return {
        status: 500,
        body: { error: "Karyawan aktif, gagal membuka sesi" },
      };
    }
  }

  return { status: 200, body: { employee: rpc.data } };
}
