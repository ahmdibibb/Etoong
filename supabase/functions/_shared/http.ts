export const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export type EdgeResponse = {
  status: number;
  body: Record<string, unknown>;
};

export function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "content-type": "application/json" },
  });
}

export function fail(status: number, message: string) {
  return json(status, { error: message });
}

export function toResponse(result: EdgeResponse) {
  return json(result.status, result.body);
}

export async function readBody(request: Request): Promise<Record<string, unknown>> {
  try {
    const body = await request.json();
    return body && typeof body === "object" ? body as Record<string, unknown> : {};
  } catch {
    return {};
  }
}

export function isUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
}

export function isPin(value: unknown): value is string {
  return typeof value === "string" && /^\d{6}$/.test(value);
}

export const DEFAULT_PIN = "123456";
export const WEAK_PIN_MESSAGE =
  "PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.";

export function isWeakPin(value: unknown): boolean {
  if (!isPin(value)) return false;
  if (/^(\d)\1{5}$/.test(value)) return true;
  let ascending = true;
  let descending = true;
  for (let i = 1; i < value.length; i += 1) {
    const delta = Number(value[i]) - Number(value[i - 1]);
    if (delta !== 1) ascending = false;
    if (delta !== -1) descending = false;
  }
  return ascending || descending;
}

export function internalEmail(employeeId: string) {
  return `emp-${employeeId}@etoong.internal`;
}

export function randomPassword() {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}
