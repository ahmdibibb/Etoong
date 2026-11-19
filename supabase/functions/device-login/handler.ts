import {
  clientIp,
  isDeviceToken,
  rejected,
  sha256Hex,
  timingSafeEqual,
  tooMany,
} from "../_shared/device.ts";
import { isPin, isUuid, type EdgeResponse } from "../_shared/http.ts";
import { record, type HandlerDeps } from "../_shared/types.ts";

const IP_WINDOW_SECONDS = 300;
const IP_WINDOW_LIMIT = 25;
const HOUR_SECONDS = 3600;
const HOUR_LIMIT = 300;

type Limit = { allowed: boolean; retry_after: number };

async function hit(
  deps: HandlerDeps,
  kind: string,
  key: string,
  seconds: number,
  limit: number,
): Promise<Limit | null> {
  const result = await deps.admin.rpc("private_rate_limit_hit", {
    p_kind: kind,
    p_key: key,
    p_window_seconds: seconds,
    p_limit: limit,
  });
  if (result.error) return null;
  const data = record(result.data);
  return {
    allowed: data.allowed === true,
    retry_after: Number(data.retry_after ?? 60),
  };
}

/**
 * Menukar token perangkat + nama + PIN menjadi `token_hash` GoTrue. Klien yang
 * memanggil `verifyOtp` supaya batas Auth tetap dihitung per IP toko.
 * Semua kegagalan identik: status 401 dan body yang sama.
 */
export async function handler(
  { body, request }: { body: Record<string, unknown>; request: Request },
  deps: HandlerDeps,
): Promise<EdgeResponse> {
  const token = body.device_token;
  const employeeId = body.employee_id;
  const pin = body.pin;

  if (!isDeviceToken(token) || !isUuid(employeeId) || !isPin(pin)) {
    return { status: 401, body: rejected };
  }

  const tokenHash = await sha256Hex(token);
  const lookup = await deps.admin.rpc("private_device_lookup", {
    p_token_hash: tokenHash,
  });
  if (lookup.error) return { status: 500, body: { error: "Terjadi kesalahan server" } };

  const device = record(lookup.data);
  const storedHash = typeof device.token_hash === "string" ? device.token_hash : "";
  if (
    !isUuid(device.id) ||
    !isUuid(device.store_id) ||
    device.revoked === true ||
    !timingSafeEqual(storedHash, tokenHash)
  ) {
    return { status: 401, body: rejected };
  }

  const deviceId = device.id;
  const storeId = device.store_id;

  const checks = [
    await hit(deps, "store", storeId, IP_WINDOW_SECONDS, IP_WINDOW_LIMIT),
    await hit(deps, "store", storeId, HOUR_SECONDS, HOUR_LIMIT),
    await hit(deps, "device", deviceId, IP_WINDOW_SECONDS, IP_WINDOW_LIMIT),
  ];

  const client = clientIp(request);
  if (client) {
    const ipKey = (await sha256Hex(`${storeId}|${client}`)).slice(0, 32);
    checks.push(
      await hit(deps, "ip", ipKey, IP_WINDOW_SECONDS, IP_WINDOW_LIMIT),
      await hit(deps, "ip", ipKey, HOUR_SECONDS, HOUR_LIMIT),
    );
  }

  if (checks.some((check) => check === null)) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }
  const limited = checks.filter((check): check is Limit => check !== null)
    .filter((check) => !check.allowed);
  if (limited.length > 0) {
    const retry = Math.max(...limited.map((check) => check.retry_after));
    return { status: 429, body: tooMany(retry) };
  }

  const blocked = await deps.admin.rpc("private_device_blocked", {
    p_device_id: deviceId,
  });
  if (blocked.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }
  if (record(blocked.data).blocked === true) {
    return { status: 429, body: tooMany(Number(record(blocked.data).retry_after ?? 900)) };
  }

  const subject = await deps.admin.rpc("private_device_login_subject", {
    p_device_id: deviceId,
    p_user_id: employeeId,
  });
  if (subject.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const subjectData = record(subject.data);
  const eligible = subjectData.eligible === true;
  const verified = eligible
    ? await deps.admin.rpc("private_check_pin", {
      p_kind: "account",
      p_subject_id: employeeId,
      p_pin: pin,
    })
    : null;
  if (verified?.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }
  const pinResult = record(verified?.data);
  if (!eligible || pinResult.ok !== true) {
    if (!eligible || pinResult.reason === "locked" || pinResult.reason === "no_pin") {
      const dummy = await deps.admin.rpc("private_device_dummy_pin", { p_pin: pin });
      if (dummy.error) {
        return { status: 500, body: { error: "Terjadi kesalahan server" } };
      }
    }
    const failure = await deps.admin.rpc("private_device_failure", {
      p_device_id: deviceId,
      p_user_id: employeeId,
    });
    if (failure.error) {
      return { status: 500, body: { error: "Terjadi kesalahan server" } };
    }
    const data = record(failure.data);
    return data.blocked === true
      ? { status: 429, body: tooMany(Number(data.retry_after ?? 900)) }
      : { status: 401, body: rejected };
  }

  const aligned = await deps.admin.rpc("private_device_align_store", {
    p_device_id: deviceId,
    p_user_id: employeeId,
  });
  if (aligned.error) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const email = typeof subjectData.email === "string" ? subjectData.email : "";
  if (email.length === 0) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const link = await deps.admin.generateLink(email);
  const hashed = link.data?.properties?.hashed_token;
  if (link.error || !hashed) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  return {
    status: 200,
    body: {
      token_hash: hashed,
      store_id: storeId,
      must_change_pin: subjectData.must_change === true,
    },
  };
}
