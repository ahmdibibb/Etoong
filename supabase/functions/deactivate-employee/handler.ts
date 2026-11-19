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

  const rpc = await deps.admin.rpc("deactivate_employee_account", {
    p_actor: actorId,
    p_employee_id: employeeId,
    p_store_id: storeId,
  });
  if (rpc.error) return mapDbError(rpc.error, "Gagal menonaktifkan karyawan");

  const userId = record(rpc.data).user_id;
  if (typeof userId === "string") {
    const banned = await deps.admin.updateUserById(userId, {
      ban_duration: "876000h",
    });
    if (banned.error) {
      return {
        status: 500,
        body: { error: "Karyawan nonaktif, gagal mencabut sesi" },
      };
    }
  }

  return { status: 200, body: { employee: rpc.data } };
}
