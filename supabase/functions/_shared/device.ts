import { record, type HandlerDeps } from "./types.ts";

const encoder = new TextEncoder();

export async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", encoder.encode(value));
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}

/** Perbandingan waktu-konstan untuk string heksadesimal sepanjang sama. */
export function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let index = 0; index < a.length; index += 1) {
    diff |= a.charCodeAt(index) ^ b.charCodeAt(index);
  }
  return diff === 0;
}

/** IP klien: entri pertama `x-forwarded-for`, lalu `cf-connecting-ip`. */
export function clientIp(request: Request): string | null {
  const forwarded = request.headers.get("x-forwarded-for");
  if (forwarded) {
    const first = forwarded.split(",")[0]?.trim();
    if (first) return first;
  }
  const cloudflare = request.headers.get("cf-connecting-ip")?.trim();
  return cloudflare && cloudflare.length > 0 ? cloudflare : null;
}

export function isDeviceToken(value: unknown): value is string {
  return typeof value === "string" && /^[A-Za-z0-9_-]{32,128}$/.test(value);
}

// Read only from an access token returned directly by GoTrue, not from a request.
export function jwtSessionId(accessToken: string): string | null {
  const parts = accessToken.split(".");
  if (parts.length !== 3 || !parts[1]) return null;
  try {
    const payload = atob(
      parts[1].replace(/-/g, "+").replace(/_/g, "/"),
    );
    const claims = JSON.parse(payload) as { session_id?: unknown };
    return typeof claims.session_id === "string" && claims.session_id.length > 0
      ? claims.session_id
      : null;
  } catch {
    return null;
  }
}

export const rejected = { error: "Permintaan masuk ditolak" };

export function tooMany(retryAfter: number) {
  return { error: "Terlalu banyak percobaan", retry_after: retryAfter };
}

export type DeviceRateLimit = { allowed: boolean; retry_after: number };

export async function hitDeviceRateLimit(
  deps: HandlerDeps,
  kind: string,
  key: string,
  seconds: number,
  limit: number,
): Promise<DeviceRateLimit | null> {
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
