import {
  isDeviceToken,
  rejected,
  sha256Hex,
  timingSafeEqual,
} from "../_shared/device.ts";
import { isUuid, type EdgeResponse } from "../_shared/http.ts";
import { record, type HandlerDeps } from "../_shared/types.ts";

/** Nama untuk layar masuk; token perangkat saja, tanpa email atau peran. */
export async function handler(
  { body }: { body: Record<string, unknown> },
  deps: HandlerDeps,
): Promise<EdgeResponse> {
  const token = body.device_token;
  if (!isDeviceToken(token)) return { status: 401, body: rejected };

  const tokenHash = await sha256Hex(token);
  const lookup = await deps.admin.rpc("private_device_lookup", {
    p_token_hash: tokenHash,
  });
  if (lookup.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const device = record(lookup.data);
  const storedHash = typeof device.token_hash === "string" ? device.token_hash : "";
  if (
    !isUuid(device.id) ||
    device.revoked === true ||
    !timingSafeEqual(storedHash, tokenHash)
  ) {
    return { status: 401, body: rejected };
  }

  const list = await deps.admin.rpc("private_device_employees", {
    p_device_id: device.id,
  });
  if (list.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const rows = Array.isArray(list.data) ? list.data : [];
  return {
    status: 200,
    body: {
      store_id: device.store_id,
      employees: rows.map((row) => {
        const item = record(row);
        return {
          employee_id: item.employee_id,
          name: item.name,
          locked: item.locked === true,
          locked_until: typeof item.locked_until === "string" ? item.locked_until : null,
          pin_is_default: item.pin_is_default === true,
          can_supervise: item.can_supervise === true,
        };
      }),
    },
  };
}
