// SPIKE PK-06S - SEKALI PAKAI, BUKAN KODE PRODUK
import { createClient } from "npm:@supabase/supabase-js@2";
import bcrypt from "npm:bcryptjs@2.4.3";

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "content-type",
};
const genericMessage = "Permintaan masuk ditolak";
const encoder = new TextEncoder();

type DeviceRecord = {
  id: string;
  name: string;
  store_id: string;
  token_hash: string;
  revoked_at?: string | null;
  last_used_at?: string | null;
};

type RequestBody = {
  device_token?: string;
  employee_id?: string;
  pin?: string;
  operation?: "login" | "enroll";
};

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "content-type": "application/json" },
  });
}

async function sha256Base64Url(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", encoder.encode(value));
  return btoa(String.fromCharCode(...new Uint8Array(digest)))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
}

function constantTimeEqual(left: string, right: string) {
  const a = encoder.encode(left);
  const b = encoder.encode(right);
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let index = 0; index < a.length; index += 1) {
    difference |= a[index] ^ b[index];
  }
  return difference === 0;
}

async function findDevice(
  admin: ReturnType<typeof createClient>,
  tokenHash: string,
) {
  let listUsersMs = 0;
  for (let page = 1; page <= 20; page += 1) {
    const listStartedAt = performance.now();
    const { data, error } = await admin.auth.admin.listUsers({
      page,
      perPage: 100,
    });
    listUsersMs += performance.now() - listStartedAt;
    if (error) throw error;
    for (const user of data.users) {
      const devices = Array.isArray(user.app_metadata?.pk06s_devices)
        ? user.app_metadata.pk06s_devices as DeviceRecord[]
        : [];
      const device = devices.find((candidate) =>
        typeof candidate?.token_hash === "string" &&
        constantTimeEqual(candidate.token_hash, tokenHash)
      );
      if (device) {
        return {
          owner: user,
          device,
          devices,
          listUsersMs,
          listUsersPages: page,
        };
      }
    }
    if (data.users.length < 100) break;
  }
  return null;
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") return json(405, { error: genericMessage });

  const startedAt = performance.now();
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return json(500, {
      error: genericMessage,
      service_role_available: Boolean(serviceRoleKey),
      service_role_length: serviceRoleKey?.length ?? 0,
    });
  }

  try {
    const body = await request.json() as RequestBody;
    const deviceToken = body.device_token ?? "";
    const employeeId = body.employee_id ?? "";
    const pin = body.pin ?? "";
    const operation = body.operation ?? "login";
    if (
      deviceToken.length < 32 ||
      !/^[0-9a-f-]{36}$/i.test(employeeId) ||
      !/^\d{6}$/.test(pin)
    ) {
      return json(401, { error: genericMessage });
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const tokenHash = await sha256Base64Url(deviceToken);
    const match = await findDevice(admin, tokenHash);
    if (!match || match.device.revoked_at) {
      return json(401, { error: genericMessage });
    }

    const [{ data: profile }, { data: membership }, userResult] =
      await Promise.all([
        admin.from("profiles").select("store_id").eq("id", employeeId)
          .maybeSingle(),
        admin.from("store_members").select("store_id, role, is_active")
          .eq("store_id", match.device.store_id)
          .eq("user_id", employeeId)
          .maybeSingle(),
        admin.auth.admin.getUserById(employeeId),
      ]);
    const employee = userResult.data.user;
    if (
      !profile ||
      profile.store_id !== match.device.store_id ||
      !membership?.is_active ||
      !employee ||
      employee.app_metadata?.etoong_internal !== true
    ) {
      return json(401, { error: genericMessage });
    }

    const nowIso = new Date().toISOString();
    const devices = match.devices.map((device) =>
      device.id === match.device.id
        ? { ...device, last_used_at: nowIso }
        : device
    );
    const ownerUpdate = await admin.auth.admin.updateUserById(match.owner.id, {
      app_metadata: {
        ...match.owner.app_metadata,
        pk06s_devices: devices,
      },
    });
    if (ownerUpdate.error) throw ownerUpdate.error;

    if (operation === "enroll") {
      const bcryptStartedAt = performance.now();
      const pinHash = await bcrypt.hash(pin, 10);
      const bcryptMs = performance.now() - bcryptStartedAt;
      const update = await admin.auth.admin.updateUserById(employeeId, {
        app_metadata: {
          ...employee.app_metadata,
          pk06s_pin_hash: pinHash,
          pk06s_failed: 0,
          pk06s_locked_until: null,
        },
      });
      if (update.error) throw update.error;
      return json(200, {
        ok: true,
        operation: "enroll",
        bcrypt_ms: Math.round(bcryptMs * 100) / 100,
        list_users_ms: Math.round(match.listUsersMs * 100) / 100,
        list_users_pages: match.listUsersPages,
        function_ms: Math.round((performance.now() - startedAt) * 100) / 100,
        service_role_available: true,
        service_role_length: serviceRoleKey.length,
      });
    }

    const metadata = employee.app_metadata ?? {};
    const lockedUntil = typeof metadata.pk06s_locked_until === "string"
      ? Date.parse(metadata.pk06s_locked_until)
      : Number.NaN;
    if (Number.isFinite(lockedUntil) && lockedUntil > Date.now()) {
      return json(401, { error: genericMessage });
    }
    if (typeof metadata.pk06s_pin_hash !== "string") {
      return json(401, { error: genericMessage });
    }

    const bcryptStartedAt = performance.now();
    const pinMatches = await bcrypt.compare(pin, metadata.pk06s_pin_hash);
    const bcryptMs = performance.now() - bcryptStartedAt;
    if (!pinMatches) {
      const failed = Number(metadata.pk06s_failed ?? 0) + 1;
      const update = await admin.auth.admin.updateUserById(employeeId, {
        app_metadata: {
          ...metadata,
          pk06s_failed: failed,
          pk06s_locked_until: failed >= 5
            ? new Date(Date.now() + 15 * 60 * 1000).toISOString()
            : null,
        },
      });
      if (update.error) throw update.error;
      return json(401, { error: genericMessage });
    }

    const reset = await admin.auth.admin.updateUserById(employeeId, {
      app_metadata: {
        ...metadata,
        pk06s_failed: 0,
        pk06s_locked_until: null,
      },
    });
    if (reset.error) throw reset.error;

    const generateLinkStartedAt = performance.now();
    const link = await admin.auth.admin.generateLink({
      type: "magiclink",
      email: employee.email ?? "",
    });
    const generateLinkMs = performance.now() - generateLinkStartedAt;
    const tokenHashResult = link.data.properties?.hashed_token;
    if (link.error || !tokenHashResult) throw link.error ?? new Error("token");

    return json(200, {
      ok: true,
      token_hash: tokenHashResult,
      bcrypt_ms: Math.round(bcryptMs * 100) / 100,
      list_users_ms: Math.round(match.listUsersMs * 100) / 100,
      list_users_pages: match.listUsersPages,
      generate_link_ms: Math.round(generateLinkMs * 100) / 100,
      function_ms: Math.round((performance.now() - startedAt) * 100) / 100,
      service_role_available: true,
      service_role_length: serviceRoleKey.length,
    });
  } catch {
    return json(401, { error: genericMessage });
  }
});
