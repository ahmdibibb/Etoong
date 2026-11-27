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

const allowedRoles = new Set(["manager", "cashier", "warehouse", "staff"]);
const duplicateEmployeeNumberMessage = "NIP sudah dipakai karyawan lain.";

function trimOptionalText(value: unknown): string | null | undefined {
  if (value == null) return null;
  if (typeof value !== "string") return undefined;
  return value.trim() || null;
}

/**
 * Buat karyawan dengan akun Auth internal. `employee_id` berasal dari klien (satu kali per
 * isian) dan menjadi kunci idempotensi. Akun Auth yatim dari percobaan
 * sebelumnya dipakai ulang hanya bila penanda internal terverifikasi.
 */
export async function handler(
  { actorId, body }: HandlerInput,
  deps: HashingDeps,
): Promise<EdgeResponse> {
  const storeId = body.store_id;
  const employeeId = body.employee_id;
  const fullName = typeof body.full_name === "string" ? body.full_name.trim() : "";
  const role = typeof body.role === "string" ? body.role.trim().toLowerCase() : "";
  const rawPin = typeof body.initial_pin === "string"
    ? body.initial_pin.trim()
    : "";
  const useDefaultPin = rawPin.length === 0;

  if (!isUuid(storeId)) return { status: 400, body: { error: "store_id tidak valid" } };
  if (!isUuid(employeeId)) {
    return { status: 400, body: { error: "employee_id tidak valid" } };
  }
  if (fullName.length === 0 || fullName.length > 100) {
    return { status: 400, body: { error: "Nama karyawan wajib 1-100 karakter" } };
  }
  if (!useDefaultPin && !isPin(rawPin)) {
    return { status: 400, body: { error: "PIN awal harus 6 digit" } };
  }
  if (!useDefaultPin && isWeakPin(rawPin)) {
    return { status: 400, body: { error: WEAK_PIN_MESSAGE } };
  }

  const position = trimOptionalText(body.position);
  if (position === undefined || (position !== null && [...position].length > 60)) {
    return { status: 400, body: { error: "Jabatan harus berupa teks, maksimal 60 karakter." } };
  }
  const rawPhone = trimOptionalText(body.phone);
  const phone = rawPhone?.replace(/[\s-]/g, "") ?? null;
  if (rawPhone === undefined || (phone !== null && !/^(?:08|\+?62)\d{8,13}$/.test(phone))) {
    return { status: 400, body: { error: "Nomor HP harus 10-15 digit dan diawali 08, 62, atau +62." } };
  }
  const employeeNumber = trimOptionalText(body.employee_number);
  if (employeeNumber === undefined ||
    (employeeNumber !== null && !/^[A-Za-z0-9]{4,20}$/.test(employeeNumber))) {
    return { status: 400, body: { error: "NIP harus 4-20 karakter, hanya huruf A-Z dan angka." } };
  }
  const rawContactEmail = trimOptionalText(body.contact_email);
  const contactEmail = rawContactEmail?.toLowerCase() ?? null;
  if (rawContactEmail === undefined ||
    (contactEmail !== null &&
      ([...contactEmail].length > 254 || !/^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$/.test(contactEmail)))) {
    return { status: 400, body: { error: "Email kontak tidak valid. Panjang maksimal 254 karakter." } };
  }

  const authorization = await deps.admin.rpc("authorize_employee_creation", {
    p_actor: actorId,
    p_store_id: storeId,
    p_role: role,
  });
  if (authorization.error) {
    return mapDbError(authorization.error, "Gagal memeriksa izin pembuatan karyawan");
  }
  if (!allowedRoles.has(role)) {
    return { status: 400, body: { error: "Peran tidak valid" } };
  }

  const exists = await deps.admin.rpc("check_employee_exists", {
    p_employee_id: employeeId,
  });
  if (exists.error) return mapDbError(exists.error, "Gagal memeriksa karyawan");
  if (exists.data === true) {
    return {
      status: 200,
      body: { employee: { employee_id: employeeId, already_exists: true } },
    };
  }

  const email = internalEmail(employeeId);
  const created = await deps.admin.createUser({
    email,
    password: randomPassword(),
    email_confirm: true,
    user_metadata: { etoong_internal: "true", full_name: fullName },
  });

  let authUserId: string;
  let createdThisCall = false;
  if (created.error || !created.data?.user) {
    if (!isEmailExists(created.error)) {
      return { status: 400, body: { error: "Gagal membuat akun karyawan" } };
    }
    const found = await deps.admin.rpc("find_internal_user_by_email", {
      p_email: email,
    });
    if (found.error) return mapDbError(found.error, "Gagal membuat akun karyawan");
    const orphan = record(found.data);
    if (orphan.is_internal !== true || !isUuid(orphan.user_id)) {
      return { status: 409, body: { error: "Data sudah ada" } };
    }
    authUserId = orphan.user_id;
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

  const rpc = await deps.admin.rpc("create_employee_account", {
    p_actor: actorId,
    p_store_id: storeId,
    p_name: fullName,
    p_role: role,
    p_employee_id: employeeId,
    p_auth_user_id: authUserId,
    p_initial_pin_hash: pinHash,
    p_is_default: useDefaultPin,
    p_position: position,
    p_phone: phone,
    p_employee_number: employeeNumber?.toUpperCase() ?? null,
    p_contact_email: contactEmail,
  });
  if (rpc.error) {
    if (createdThisCall) await deleteNewAuthUser(deps.admin, authUserId);
    if (rpc.error.code === "23514" && rpc.error.message === duplicateEmployeeNumberMessage) {
      return { status: 400, body: { error: duplicateEmployeeNumberMessage } };
    }
    return mapDbError(rpc.error, "Gagal membuat karyawan");
  }

  return { status: 200, body: { employee: rpc.data } };
}
