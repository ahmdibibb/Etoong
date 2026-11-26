import assert from "node:assert/strict";
import test from "node:test";

import { handler as login } from "../device-login/handler.ts";
import { handler as employees } from "../device-employees/handler.ts";

const DEVICE = "90000000-0000-0000-0000-000000000001";
const STORE = "10000000-0000-0000-0000-000000000001";
const EMP = "31000000-0000-0000-0000-000000000001";
const TOKEN = "x".repeat(43);
const SESSION_ID = "40000000-0000-0000-0000-000000000001";

function fakeJwt(sessionId = SESSION_ID) {
  const encode = (value) =>
    Buffer.from(JSON.stringify(value)).toString("base64url");
  return `${encode({ alg: "HS256" })}.${encode({ session_id: sessionId })}.sig`;
}

function fakeAdmin(overrides = {}) {
  const calls = [];
  const admin = {
    calls,
    async rpc(name, params) {
      calls.push({ name, params });
      return overrides.rpc?.(name, params) ?? { data: null, error: null };
    },
    async generateLink(email) {
      calls.push({ name: "generateLink", params: email });
      return overrides.generateLink?.(email) ?? {
        data: { properties: { hashed_token: "hash-from-gotrue" } },
        error: null,
      };
    },
  };
  return admin;
}

function request(headers = {}) {
  return new Request("https://example.test/device-login", {
    method: "POST",
    headers,
  });
}

function fakeAnon(overrides = {}) {
  const calls = [];
  const anon = {
    calls,
    async verifyOtp(tokenHash) {
      calls.push({ name: "verifyOtp", params: tokenHash });
      return overrides.verifyOtp?.(tokenHash) ?? {
        data: {
          session: {
            access_token: fakeJwt(),
            refresh_token: "refresh-token",
            expires_at: 1766000000,
          },
        },
        error: null,
      };
    },
  };
  return anon;
}

function deps(admin, anon = fakeAnon()) {
  return { admin, anon };
}

function loginBody(extra = {}) {
  return { device_token: TOKEN, employee_id: EMP, pin: "123456", ...extra };
}

/** RPC default untuk jalur sukses. */
function successRpc(name) {
  if (name === "private_device_lookup") {
    return {
      data: {
        id: DEVICE,
        store_id: STORE,
        token_hash: "8c4e".padEnd(64, "0"),
        revoked: false,
      },
      error: null,
    };
  }
  if (name === "private_rate_limit_hit") {
    return { data: { allowed: true, retry_after: 1 }, error: null };
  }
  if (name === "private_device_blocked") {
    return { data: { blocked: false, retry_after: 900 }, error: null };
  }
  if (name === "private_device_login_subject") {
    return {
      data: {
        eligible: true,
        email: "emp-1@etoong.internal",
        must_change: false,
        pin_is_default: false,
      },
      error: null,
    };
  }
  if (name === "private_check_pin") return { data: { ok: true }, error: null };
  if (name === "private_device_align_store") return { data: null, error: null };
  if (name === "private_device_bind_session") {
    return { data: { ok: true }, error: null };
  }
  if (name === "private_device_failure") {
    return { data: { blocked: false }, error: null };
  }
  return { data: null, error: null };
}

async function realHash() {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(TOKEN),
  );
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}

test("sukses: sesi server + store + must_change, tanpa token_hash", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) =>
      name === "private_device_lookup"
        ? {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        }
        : successRpc(name, params),
  });
  const anon = fakeAnon();

  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin, anon),
  );

  assert.deepEqual(result, {
    status: 200,
    body: {
      access_token: fakeJwt(),
      refresh_token: "refresh-token",
      expires_at: 1766000000,
      store_id: STORE,
      must_change_pin: false,
      pin_is_default: false,
    },
  });
  assert.ok(!("token_hash" in result.body));
  assert.ok(!JSON.stringify(result.body).includes("hash-from-gotrue"));
  assert.deepEqual(anon.calls, [
    { name: "verifyOtp", params: "hash-from-gotrue" },
  ]);
  const bound = admin.calls.find((call) =>
    call.name === "private_device_bind_session"
  );
  assert.deepEqual(bound.params, {
    p_device_id: DEVICE,
    p_user_id: EMP,
    p_session_id: SESSION_ID,
  });
  assert.ok(!admin.calls.some((call) => call.name === "createUser"));
  assert.ok(
    !admin.calls.some((call) => call.name === "private_device_failure"),
  );
});

test("verifyOtp gagal: 500 tanpa mencatat sesi", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) =>
      name === "private_device_lookup"
        ? {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        }
        : successRpc(name, params),
  });
  const anon = fakeAnon({
    verifyOtp: () => ({ data: null, error: { message: "otp salah" } }),
  });

  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin, anon),
  );

  assert.equal(result.status, 500);
  assert.ok(!admin.calls.some((call) =>
    call.name === "private_device_bind_session"
  ));
  assert.ok(!JSON.stringify(result.body).includes("refresh-token"));
});

test("GoTrue 429: fungsi mengembalikan 429 generik dengan retry_after", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => name === "private_device_lookup"
      ? {
        data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
        error: null,
      }
      : successRpc(name),
  });
  const anon = fakeAnon({
    verifyOtp: () => ({
      data: null,
      error: { status: 429, message: "detail internal Auth" },
    }),
  });
  const result = await login({ body: loginBody(), request: request() }, deps(admin, anon));

  assert.deepEqual(result, {
    status: 429,
    body: { error: "Terlalu banyak percobaan", retry_after: 300 },
  });
  assert.ok(!admin.calls.some((call) => call.name === "private_device_bind_session"));
});

test("token akses tanpa session_id: 500 tanpa mencatat sesi", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) =>
      name === "private_device_lookup"
        ? {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        }
        : successRpc(name, params),
  });
  const anon = fakeAnon({
    verifyOtp: () => ({
      data: {
        session: {
          access_token: "bukan-jwt",
          refresh_token: "refresh-token",
          expires_at: 1,
        },
      },
      error: null,
    }),
  });

  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin, anon),
  );

  assert.equal(result.status, 500);
  assert.ok(!admin.calls.some((call) =>
    call.name === "private_device_bind_session"
  ));
});

test("gagal mencatat sesi: 500 tanpa token ke klien", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_bind_session") {
        return { data: null, error: { code: "42501", message: "gagal" } };
      }
      return successRpc(name, params);
    },
  });

  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );

  assert.equal(result.status, 500);
  const text = JSON.stringify(result.body);
  assert.ok(!text.includes("refresh-token"));
  assert.ok(!text.includes(fakeJwt()));
  assert.ok(!text.includes("token_hash"));
});

test("sessions_deleted false: 200 dan field internal tidak bocor ke klien", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_bind_session") {
        return { data: { ok: true, sessions_deleted: false }, error: null };
      }
      return successRpc(name, params);
    },
  });

  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );

  assert.equal(result.status, 200);
  assert.ok(!("sessions_deleted" in result.body));
  assert.equal(result.body.refresh_token, "refresh-token");
});

test("bentuk salah: token, uuid, PIN -> 401 seragam", async () => {
  const admin = fakeAdmin({ rpc: successRpc });
  for (const body of [
    loginBody({ device_token: "pendek" }),
    loginBody({ employee_id: "bukan-uuid" }),
    loginBody({ pin: "12345" }),
  ]) {
    const result = await login({ body, request: request() }, deps(admin));
    assert.equal(result.status, 401);
    assert.deepEqual(result.body, { error: "Permintaan masuk ditolak" });
  }
  assert.equal(admin.calls.length, 0);
});

test("token tidak dikenal atau dicabut -> 401", async () => {
  for (const data of [
    {},
    { id: DEVICE, store_id: STORE, token_hash: await realHash(), revoked: true },
  ]) {
    const admin = fakeAdmin({
      rpc: () => ({ data, error: null }),
    });
    const result = await login(
      { body: loginBody(), request: request() },
      deps(admin),
    );
    assert.equal(result.status, 401);
  }
});

test("hash tidak cocok (hash lain) -> 401", async () => {
  const admin = fakeAdmin({
    rpc: () => ({
      data: {
        id: DEVICE,
        store_id: STORE,
        token_hash: "f".repeat(64),
        revoked: false,
      },
      error: null,
    }),
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 401);
});

test("bukan anggota -> 401 dan kegagalan dicatat", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_login_subject") {
        return { data: { eligible: false }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 401);
  assert.ok(admin.calls.some((call) => call.name === "private_device_failure"));
});

test("PIN salah atau terkunci -> 401", async () => {
  const hash = await realHash();
  for (const pinResult of [
    { ok: false, reason: "wrong_pin", locked_until: null },
    { ok: false, reason: "locked", locked_until: "2026-01-01T00:00:00Z" },
  ]) {
    const admin = fakeAdmin({
      rpc: (name) => {
        if (name === "private_device_lookup") {
          return {
            data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
            error: null,
          };
        }
        if (name === "private_check_pin") return { data: pinResult, error: null };
        return successRpc(name);
      },
    });
    const result = await login(
      { body: loginBody(), request: request() },
      deps(admin),
    );
    assert.equal(result.status, 401);
    assert.deepEqual(result.body, { error: "Permintaan masuk ditolak" });
  }
});

test("batas laju per toko -> 429 + retry_after", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_rate_limit_hit" && params.p_kind === "store") {
        return { data: { allowed: false, retry_after: 120 }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 429);
  assert.equal(result.body.retry_after, 120);
});

test("batas laju per perangkat -> 429", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name, params) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_rate_limit_hit" && params.p_kind === "device") {
        return { data: { allowed: false, retry_after: 60 }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 429);
});

test("batas laju per IP memakai entri pertama x-forwarded-for", async () => {
  const hash = await realHash();
  let ipKey = "";
  const admin = fakeAdmin({
    rpc: (name, params) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_rate_limit_hit" && params.p_kind === "ip") {
        ipKey = params.p_key;
        return { data: { allowed: false, retry_after: 30 }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    {
      body: loginBody(),
      request: request({ "x-forwarded-for": "10.1.2.3, 172.16.0.1" }),
    },
    deps(admin),
  );
  assert.equal(result.status, 429);
  assert.equal(ipKey.length, 32);
  assert.match(ipKey, /^[0-9a-f]{32}$/);
});

test("tanpa header IP: lapisan IP dilewati", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      return successRpc(name);
    },
  });
  await login({ body: loginBody(), request: request() }, deps(admin));
  assert.ok(
    !admin.calls.some(
      (call) =>
        call.name === "private_rate_limit_hit" && call.params.p_kind === "ip",
    ),
  );
});

test("kunci massal aktif -> 429 sebelum periksa PIN", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_blocked") {
        return { data: { blocked: true, retry_after: 900 }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 429);
  assert.ok(!admin.calls.some((call) => call.name === "private_check_pin"));
});

test("kegagalan yang memicu blokir -> 429", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_check_pin") {
        return { data: { ok: false }, error: null };
      }
      if (name === "private_device_failure") {
        return { data: { blocked: true }, error: null };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 429);
});

test("lima sebab gagal memberi body dan status identik", async () => {
  const hash = await realHash();
  const variants = [
    { lookup: {} },
    { lookup: { revoked: true } },
    { subject: false },
    { pin: { ok: false } },
    { pin: { ok: false, reason: "locked" } },
  ];
  for (const variant of variants) {
    const admin = fakeAdmin({
      rpc: (name) => {
        if (name === "private_device_lookup") {
          return {
            data: variant.lookup ?? {
              id: DEVICE,
              store_id: STORE,
              token_hash: hash,
              revoked: false,
            },
            error: null,
          };
        }
        if (name === "private_device_login_subject") {
          return {
            data: { eligible: variant.subject ?? true, email: "a@b.c" },
            error: null,
          };
        }
        if (name === "private_check_pin") {
          return { data: variant.pin ?? { ok: true }, error: null };
        }
        return successRpc(name);
      },
    });
    const result = await login(
      { body: loginBody(), request: request() },
      deps(admin),
    );
    assert.equal(result.status, 401);
    assert.deepEqual(result.body, { error: "Permintaan masuk ditolak" });
  }
});

test("generateLink gagal -> 500 generik", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) =>
      name === "private_device_lookup"
        ? {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        }
        : successRpc(name),
    generateLink: () => ({ data: null, error: { message: "gagal" } }),
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.status, 500);
  assert.deepEqual(result.body, { error: "Terjadi kesalahan server" });
});

for (const rpcFailure of ["private_rate_limit_hit", "private_device_align_store"]) {
  test(`${rpcFailure} gagal: tidak menerbitkan tautan masuk`, async () => {
    const hash = await realHash();
    const admin = fakeAdmin({
      rpc: (name) => {
        if (name === "private_device_lookup") {
          return {
            data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
            error: null,
          };
        }
        if (name === rpcFailure) return { data: null, error: { message: "gagal" } };
        return successRpc(name);
      },
    });
    const result = await login({ body: loginBody(), request: request() }, deps(admin));
    assert.equal(result.status, 500);
    assert.ok(!admin.calls.some((call) => call.name === "generateLink"));
  });
}

test("must_change diteruskan dan toko diselaraskan", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_login_subject") {
        return {
          data: { eligible: true, email: "a@b.c", must_change: true },
          error: null,
        };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.body.must_change_pin, true);
  assert.ok(
    admin.calls.some((call) => call.name === "private_device_align_store"),
  );
});

test("pin_is_default diteruskan di respons masuk", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_login_subject") {
        return {
          data: {
            eligible: true,
            email: "a@b.c",
            must_change: false,
            pin_is_default: true,
          },
          error: null,
        };
      }
      return successRpc(name);
    },
  });
  const result = await login(
    { body: loginBody(), request: request() },
    deps(admin),
  );
  assert.equal(result.body.pin_is_default, true);
  assert.equal(result.body.must_change_pin, false);
});

test("daftar perangkat: cabang dan kemampuan mengawasi tanpa email atau hash", async () => {
  const hash = await realHash();
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "private_device_lookup") {
        return {
          data: { id: DEVICE, store_id: STORE, token_hash: hash, revoked: false },
          error: null,
        };
      }
      if (name === "private_device_employees") {
        return {
          data: [
            { employee_id: EMP, name: "Manajer", locked: false, pin_is_default: true, can_supervise: true, locked_until: null },
            { employee_id: "y", name: "Gudang", locked: true, pin_is_default: false, locked_until: "2026-11-27T12:03:04.000Z" },
            { employee_id: "z", name: "Staf", locked: true },
          ],
          error: null,
        };
      }
      return { data: null, error: null };
    },
  });
  const result = await employees({ body: { device_token: TOKEN } }, deps(admin));
  assert.deepEqual(result, {
    status: 200,
    body: {
      store_id: STORE,
      employees: [
        { employee_id: EMP, name: "Manajer", locked: false, pin_is_default: true, can_supervise: true, locked_until: null },
        { employee_id: "y", name: "Gudang", locked: true, pin_is_default: false, can_supervise: false, locked_until: "2026-11-27T12:03:04.000Z" },
        { employee_id: "z", name: "Staf", locked: true, pin_is_default: false, can_supervise: false, locked_until: null },
      ],
    },
  });
  assert.ok(!JSON.stringify(result.body).includes("@"));
});

test("daftar nama: token salah atau dicabut -> 401", async () => {
  for (const data of [
    {},
    { id: DEVICE, store_id: STORE, token_hash: "f".repeat(64), revoked: true },
  ]) {
    const admin = fakeAdmin({ rpc: () => ({ data, error: null }) });
    const result = await employees(
      { body: { device_token: TOKEN } },
      deps(admin),
    );
    assert.equal(result.status, 401);
  }
});
