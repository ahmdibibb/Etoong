import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import test from "node:test";
import { createPublicEdge } from "../_shared/edge.ts";
import { handler } from "../device-pair/handler.ts";

const DEVICE = "90000000-0000-0000-0000-000000000001";
const STORE = "10000000-0000-0000-0000-000000000001";
const TOKEN_HASH = "a".repeat(64);
const sha = (value) => createHash("sha256").update(value).digest("hex");
const valid = { code: "aBc \t- dEf", device_token_hash: TOKEN_HASH };
const rejected = { status: 400, body: { error: "Kode pasang tidak valid atau sudah tidak berlaku" } };

function setup(reply = (name) => name === "private_rate_limit_hit"
  ? { data: { allowed: true, retry_after: 1 } }
  : { data: { ok: false } }) {
  const calls = [];
  const admin = {
    async rpc(name, params) {
      calls.push({ name, params });
      return reply(name, params);
    },
  };
  const edge = createPublicEdge({
    loadEnv: () => ({ url: "https://example.test", serviceRoleKey: "test", anonKey: "test" }),
    deferBody: true,
    handle: ({ request }) => handler({ request }, { admin }),
  });
  return {
    calls,
    async send(body, headers = {}, raw = false) {
      const response = await edge(new Request("https://example.test/device-pair", {
        method: "POST", headers, body: raw ? body : JSON.stringify(body),
      }));
      return { status: response.status, body: await response.json(), headers: response.headers };
    },
  };
}

test("body rusak tetap memakai bucket IP dan global sebelum ditolak", async () => {
  const { calls, send } = setup();
  const { status, body } = await send("{", { "x-forwarded-for": "203.0.113.9, 192.0.2.2" }, true);
  assert.deepEqual({ status, body }, rejected);
  assert.deepEqual(calls, [
    { name: "private_rate_limit_hit", params: {
      p_kind: "pair_ip", p_key: sha("pair|203.0.113.9").slice(0, 32),
      p_window_seconds: 900, p_limit: 5,
    } },
    { name: "private_rate_limit_hit", params: {
      p_kind: "pair_global", p_key: "global", p_window_seconds: 900, p_limit: 100,
    } },
  ]);
});

test("format salah, hash salah, dan semua penolakan RPC memberi status dan body yang sama", async () => {
  const { send, calls } = setup();
  for (const input of [{ ...valid, code: "O00-LL1" }, { ...valid, code: "abßde" },
    { ...valid, device_token_hash: "salah" }, valid, { ...valid, code: "ABC-DEG" }]) {
    const { status, body } = await send(input);
    assert.deepEqual({ status, body }, rejected);
  }
  assert.equal(calls.filter(({ name }) => name === "private_redeem_pairing_code").length, 2);
  assert.equal(calls.filter(({ name }) => name === "private_rate_limit_hit").length, 10);
  assert.equal(calls[0].params.p_key, "unknown");
});

for (const [ip, global, retry] of [[60, null, 60], [null, 120, 120], [60, 120, 120]]) {
  test(`429 sebelum parsing: IP=${ip}, global=${global}`, async () => {
    const { calls, send } = setup((_name, params) => {
      const retryAfter = params.p_kind === "pair_ip" ? ip : global;
      return { data: { allowed: retryAfter === null, retry_after: retryAfter ?? 1 } };
    });
    const { status, body, headers } = await send("{", {}, true);
    assert.equal(status, 429);
    assert.deepEqual(body, { error: "Terlalu banyak percobaan", retry_after: retry });
    assert.equal(headers.get("retry-after"), String(retry));
    assert.equal(calls.length, 2);
  });
}

test("batas laju diperiksa sebelum Request.json dibaca", async () => {
  const calls = [];
  const request = new Request("https://example.test/device-pair");
  request.json = async () => {
    calls.push("json");
    return valid;
  };
  await handler({ request }, { admin: { async rpc(name, params) {
    calls.push(params.p_kind ?? name);
    return { data: { allowed: true, ok: false } };
  } } });
  assert.deepEqual(calls, ["pair_ip", "pair_global", "json", "private_redeem_pairing_code"]);
});

test("sukses tanpa sesi mengirim ID dan nama saja; RPC mendapat hash kode ternormalisasi", async () => {
  const { calls, send } = setup((name) => name === "private_rate_limit_hit"
    ? { data: { allowed: true } }
    : { data: { ok: true, device_id: DEVICE, store_id: STORE, name: "Perangkat 1 · Toko", code_hash: "jangan kirim" } });
  const { status, body, headers } = await send(valid);
  assert.equal(status, 200);
  assert.deepEqual(body, { device_id: DEVICE, store_id: STORE, name: "Perangkat 1 · Toko" });
  assert.equal(headers.get("cache-control"), "no-store");
  assert.deepEqual(calls.at(-1), { name: "private_redeem_pairing_code", params: {
    p_code_hash: sha("ABCDEF"), p_token_hash: TOKEN_HASH,
  } });
});

test("galat RPC atau transport menghasilkan 500 umum dan tidak menulis rahasia ke console", async (t) => {
  const spies = ["log", "info", "warn", "error", "debug"].map((name) =>
    t.mock.method(console, name, () => {}));
  const detail = `${valid.code} ${TOKEN_HASH} ${sha("ABCDEF")}`;
  for (const failOn of ["pair_ip", "pair_global", "redeem", "transport"]) {
    const { send } = setup((name, params) => {
      if (failOn === "transport") {
        const error = new Error(detail);
        error.name = detail;
        throw error;
      }
      if (params.p_kind === failOn || (failOn === "redeem" && name === "private_redeem_pairing_code")) {
        return { error: { message: detail, details: detail } };
      }
      return { data: { allowed: true, ok: false } };
    });
    const { status, body } = await send(valid);
    assert.equal(status, 500);
    assert.deepEqual(body, { error: "Terjadi kesalahan server" });
  }
  assert.ok(spies.every((spy) => spy.mock.callCount() === 0));
});
