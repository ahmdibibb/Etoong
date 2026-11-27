import { clientIp, hitDeviceRateLimit, sha256Hex, tooMany } from "../_shared/device.ts";
import { isUuid, readBody, type EdgeResponse } from "../_shared/http.ts";
import { record, type HandlerDeps } from "../_shared/types.ts";

const windowSeconds = 900;
const invalidCode = {
  status: 400,
  body: { error: "Kode pasang tidak valid atau sudah tidak berlaku" },
};
const serverError = { status: 500, body: { error: "Terjadi kesalahan server" } };

export async function handler(
  { request }: { request: Request },
  deps: HandlerDeps,
): Promise<EdgeResponse> {
  try {
    const ip = clientIp(request);
    const ipKey = ip ? (await sha256Hex(`pair|${ip}`)).slice(0, 32) : "unknown";
    const [perIp, global] = await Promise.all([
      hitDeviceRateLimit(deps, "pair_ip", ipKey, windowSeconds, 5),
      hitDeviceRateLimit(deps, "pair_global", "global", windowSeconds, 100),
    ]);
    if (!perIp || !global) return serverError;
    if (!perIp.allowed || !global.allowed) {
      const retryAfter = Math.max(
        perIp.allowed ? 0 : perIp.retry_after,
        global.allowed ? 0 : global.retry_after,
      );
      return { status: 429, body: tooMany(retryAfter) };
    }

    const body = await readBody(request);
    const code = typeof body.code === "string" ? body.code.replace(/[\s-]/g, "") : "";
    const tokenHash = body.device_token_hash;
    if (!/^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/i.test(code) ||
      typeof tokenHash !== "string" || !/^[0-9a-f]{64}$/.test(tokenHash)) {
      return invalidCode;
    }

    const result = await deps.admin.rpc("private_redeem_pairing_code", {
      p_code_hash: await sha256Hex(code.toUpperCase()),
      p_token_hash: tokenHash,
    });
    if (result.error) return serverError;
    const { ok, device_id, name, store_id } = record(result.data);
    if (ok === false) return invalidCode;
    if (ok !== true || !isUuid(device_id) || typeof name !== "string" || !isUuid(store_id)) {
      return serverError;
    }
    return { status: 200, body: { device_id, name, store_id } };
  } catch {
    return serverError;
  }
}
