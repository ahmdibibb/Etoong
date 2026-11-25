import { isEmailExists, mapDbError } from "../_shared/errors.ts";
import { deleteNewAuthUser } from "../_shared/compensation.ts";
import {
  DEFAULT_PIN,
  internalEmail,
  isPin,
  isUuid,
  isWeakPin,
  randomPassword,
  WEAK_PIN_MESSAGE,
  type EdgeResponse,
} from "../_shared/http.ts";
import {
  record,
  type HashingDeps,
  type HandlerInput,
} from "../_shared/types.ts";

/**
 * Tautkan karyawan lama ke akun internal baru. Izin diperiksa lewat
 * `employee_link_state` sebelum nama atau status tautan dibaca.
 */
export async function handler(
  { actorId, body }: HandlerInput,
  deps: HashingDeps,
): Promise<EdgeResponse> {
  const storeId = body.store_id;
  const employeeId = body.employee_id;
  const rawPin = typeof body.initial_pin === "string"
    ? body.initial_pin.trim()
    : "";
  const useDefaultPin = rawPin.length === 0;

  if (!isUuid(storeId)) return { status: 400, body: { error: "store_id tidak valid" } };
  if (!isUuid(employeeId)) {
    return { status: 400, body: { error: "employee_id tidak valid" } };
  }
  if (!useDefaultPin && !isPin(rawPin)) {
    return { status: 400, body: { error: "PIN awal harus 6 digit" } };
  }
  if (!useDefaultPin && isWeakPin(rawPin)) {
    return { status: 400, body: { error: WEAK_PIN_MESSAGE } };
  }

  const state = await deps.admin.rpc("employee_link_state", {
    p_actor: actorId,
    p_store_id: storeId,
    p_employee_id: employeeId,
  });
  if (state.error) return mapDbError(state.error, "Gagal menautkan akun");
  const linkState = record(state.data);
  if (linkState.already_linked === true) {
    return {
      status: 200,
      body: { already_linked: true, employee_id: employeeId },
    };
  }

  const email = internalEmail(employeeId);
  const created = await deps.admin.createUser({
    email,
    password: randomPassword(),
    email_confirm: true,
    user_metadata: {
      etoong_internal: "true",
      full_name: typeof linkState.name === "string" ? linkState.name : "",
    },
  });

  let authUserId: string;
  let createdThisCall = false;
  if (created.error || !created.data?.user) {
    if (!isEmailExists(created.error)) {
      return { status: 400, body: { error: "Gagal membuat akun karyawan" } };
    }
    const orphan = await deps.admin.rpc("find_internal_user_by_email", {
      p_email: email,
    });
    if (orphan.error) {
      return mapDbError(orphan.error, "Gagal membuat akun karyawan");
    }
    const row = record(orphan.data);
    if (row.is_internal !== true || !isUuid(row.user_id)) {
      return { status: 409, body: { error: "Data sudah ada" } };
    }
    authUserId = row.user_id;
  } else {
    authUserId = created.data.user.id;
    createdThisCall = true;
  }

  let pinHash: string;
  try {
    const marked = await deps.admin.updateUserById(authUserId, {
      app_metadata: { etoong_internal: true },
    });
    if (marked.error) throw marked.error;
    pinHash = await deps.hashPin(useDefaultPin ? DEFAULT_PIN : rawPin);
  } catch {
    if (createdThisCall) await deleteNewAuthUser(deps.admin, authUserId);
    return { status: 500, body: { error: "Gagal menyiapkan akun karyawan" } };
  }

  const rpc = await deps.admin.rpc("link_employee_account", {
    p_actor: actorId,
    p_employee_id: employeeId,
    p_auth_user_id: authUserId,
    p_pin_hash: pinHash,
    p_store_id: storeId,
    p_is_default: useDefaultPin,
  });
  if (rpc.error) {
    if (createdThisCall) await deleteNewAuthUser(deps.admin, authUserId);
    return mapDbError(rpc.error, "Gagal menautkan akun");
  }

  return { status: 200, body: { employee: rpc.data } };
}
