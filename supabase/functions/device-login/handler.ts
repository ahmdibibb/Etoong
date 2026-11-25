import {
  clientIp,
  isDeviceToken,
  jwtSessionId,
  rejected,
  sha256Hex,
  timingSafeEqual,
  tooMany,
} from "../_shared/device.ts";
import { isPin, isUuid, type EdgeResponse } from "../_shared/http.ts";
import {
  record,
  type AnonClient,
  type HandlerDeps,
} from "../_shared/types.ts";

const IP_WINDOW_SECONDS = 300;
const IP_WINDOW_LIMIT = 25;
const HOUR_SECONDS = 3600;
const HOUR_LIMIT = 300;
const AUTH_RETRY_SECONDS = 300;

export type LoginDeps = HandlerDeps & { anon: AnonClient };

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

export async function handler(
  { body, request }: { body: Record<string, unknown>; request: Request },
  deps: LoginDeps,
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
  if (link.error?.status === 429) {
    return { status: 429, body: tooMany(AUTH_RETRY_SECONDS) };
  }
  const hashed = link.data?.properties?.hashed_token;
  if (link.error || !hashed) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const otp = await deps.anon.verifyOtp(hashed);
  if (otp.error?.status === 429) {
    return { status: 429, body: tooMany(AUTH_RETRY_SECONDS) };
  }
  const session = otp.data?.session;
  if (
    otp.error || !session?.access_token || !session.refresh_token ||
    !Number.isFinite(session.expires_at)
  ) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const sessionId = jwtSessionId(session.access_token);
  if (!isUuid(sessionId)) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }

  const bound = await deps.admin.rpc("private_device_bind_session", {
    p_device_id: deviceId,
    p_user_id: employeeId,
    p_session_id: sessionId,
  });
  if (bound.error || record(bound.data).ok !== true) {
    return { status: 500, body: { error: "Terjadi kesalahan server" } };
  }
  // Internal only: old Auth rows may survive a denied DELETE; the session record
  // is still revoked. Never surfaced to the client.
  if (record(bound.data).sessions_deleted === false) {
    console.error("device_session_auth_delete_failed");
  }

  return {
    status: 200,
    body: {
      access_token: session.access_token,
      refresh_token: session.refresh_token,
      expires_at: session.expires_at,
      store_id: storeId,
      must_change_pin: subjectData.must_change === true,
      pin_is_default: subjectData.pin_is_default === true,
    },
  };
}
