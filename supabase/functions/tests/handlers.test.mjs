import assert from "node:assert/strict";
import test from "node:test";

import { createEdge } from "../_shared/edge.ts";
import { handler as activate } from "../activate-employee/handler.ts";
import { handler as create } from "../create-employee/handler.ts";
import { handler as deactivate } from "../deactivate-employee/handler.ts";
import { handler as migrate } from "../migrate-employee/handler.ts";

const STORE = "10000000-0000-0000-0000-000000000001";
const EMP = "30000000-0000-0000-0000-000000000001";
const AUTH = "31000000-0000-0000-0000-000000000001";
const ACTOR = "00000000-0000-0000-0000-000000000001";

function fakeAdmin(overrides = {}) {
  const calls = [];
  const record = (kind, name, payload) => calls.push({ kind, name, payload });
  const admin = {
    calls,
    async rpc(name, params) {
      record("rpc", name, params);
      return overrides.rpc?.(name, params) ?? { data: null, error: null };
    },
    async createUser(input) {
      record("createUser", "createUser", input);
      return overrides.createUser?.(input) ?? {
        data: { user: { id: AUTH } },
        error: null,
      };
    },
    async deleteUser(id) {
      record("deleteUser", "deleteUser", id);
      return overrides.deleteUser?.(id) ?? { error: null };
    },
    async updateUserById(id, attrs) {
      record("updateUserById", "updateUserById", { id, attrs });
      return overrides.updateUserById?.(id, attrs) ?? { error: null };
    },
  };
  return admin;
}

function deps(admin) {
  return { admin, hashPin: async () => "hashed-pin" };
}

function createBody(extra = {}) {
  return {
    store_id: STORE,
    employee_id: EMP,
    full_name: "Kasir Baru",
    role: "cashier",
    initial_pin: "246810",
    ...extra,
  };
}

for (const [name, actor, store, role] of [
  ["Kasir", "00000000-0000-0000-0000-000000000003", STORE, "staff"],
  ["Manajer meminta Manajer", ACTOR, STORE, "manager"],
  ["Manajer meminta Owner", ACTOR, STORE, "owner"],
  ["Manajer pada toko lain", ACTOR, "10000000-0000-0000-0000-000000000002", "staff"],
]) {
  test(`create preflight: ${name} ditolak sebelum replay atau panggilan Auth`, async () => {
    const admin = fakeAdmin({
      rpc(name) {
        if (name === "authorize_employee_creation") {
          return { data: null, error: { code: "42501", message: "detail izin internal" } };
        }
        return { data: true, error: null };
      },
    });
    const result = await create(
      { actorId: actor, body: createBody({ role, store_id: store }) }, deps(admin),
    );
    assert.deepEqual(result, { status: 403, body: { error: "Akses ditolak" } });
    assert.deepEqual(admin.calls, [{
      kind: "rpc", name: "authorize_employee_creation",
      payload: { p_actor: actor, p_store_id: store, p_role: role },
    }]);
  });
}

test("create: sukses tanpa email/PIN di respons", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "create_employee_account") {
        return {
          data: { employee_id: EMP, name: "Kasir Baru", role: "cashier" },
          error: null,
        };
      }
      return { data: null, error: null };
    },
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 200);
  const text = JSON.stringify(result.body);
  assert.ok(!text.includes("@etoong.internal"));
  assert.ok(!text.includes("123456"));
  const rpc = admin.calls.find((call) => call.name === "create_employee_account");
  assert.deepEqual(rpc.payload, {
    p_actor: ACTOR,
    p_store_id: STORE,
    p_name: "Kasir Baru",
    p_role: "cashier",
    p_employee_id: EMP,
    p_auth_user_id: AUTH,
    p_initial_pin_hash: "hashed-pin",
    p_is_default: false,
    p_position: null,
    p_phone: null,
    p_employee_number: null,
    p_contact_email: null,
  });
});

test("create: peran staff ditolak 400 tanpa panggilan Auth", async () => {
  const admin = fakeAdmin();
  const result = await create(
    { actorId: ACTOR, body: createBody({ role: "staff" }) },
    deps(admin),
  );
  assert.deepEqual(result, { status: 400, body: { error: "Peran tidak valid" } });
  assert.deepEqual(admin.calls.map((c) => c.name), ["authorize_employee_creation"]);
});

test("create: detail dinormalisasi untuk RPC, Auth tetap memakai email internal", async () => {
  const admin = fakeAdmin();
  const position = "📦".repeat(60);
  const result = await create({
    actorId: ACTOR,
    body: createBody({
      position: ` ${position} `,
      phone: " +62\t812-345-67 ",
      employee_number: " ab12 ",
      contact_email: " KASIR+TOKO@CONTOH.CO.ID ",
    }),
  }, deps(admin));
  assert.equal(result.status, 200);
  const rpc = admin.calls.find((call) => call.name === "create_employee_account");
  assert.deepEqual(
    [rpc.payload.p_position, rpc.payload.p_phone, rpc.payload.p_employee_number, rpc.payload.p_contact_email],
    [position, "+6281234567", "AB12", "kasir+toko@contoh.co.id"],
  );
  const created = admin.calls.find((call) => call.kind === "createUser");
  assert.equal(created.payload.email, `emp-${EMP}@etoong.internal`);
  assert.doesNotMatch(JSON.stringify(created.payload), /kasir\+toko/i);
  const updated = admin.calls.find((call) => call.kind === "updateUserById");
  assert.deepEqual(updated.payload, { id: AUTH, attrs: { app_metadata: { etoong_internal: true } } });
});

for (const [label, value] of [["null", null], ["teks kosong", " \t\n "]]) {
  test(`create: detail ${label} dikirim sebagai null`, async () => {
    const admin = fakeAdmin();
    const result = await create({
      actorId: ACTOR,
      body: createBody({ position: value, phone: value, employee_number: value, contact_email: value }),
    }, deps(admin));
    assert.equal(result.status, 200);
    const { payload } = admin.calls.find((call) => call.name === "create_employee_account");
    assert.deepEqual(
      [payload.p_position, payload.p_phone, payload.p_employee_number, payload.p_contact_email],
      [null, null, null, null],
    );
  });
}

for (const [phone, expected] of [
  ["08 123-456-789", "08123456789"],
  ["62 812-3456-789012", "628123456789012"],
]) {
  test(`create: nomor HP ${phone} diterima`, async () => {
    const admin = fakeAdmin();
    const result = await create({
      actorId: ACTOR,
      body: createBody({ phone }),
    }, deps(admin));
    assert.equal(result.status, 200);
    const { payload } = admin.calls.find((call) => call.name === "create_employee_account");
    assert.equal(payload.p_phone, expected);
  });
}

for (const [field, value, label, message] of [
  ["position", 42, "tipe salah", /Jabatan/],
  ["position", "📦".repeat(61), "lebih dari 60 karakter", /Jabatan/],
  ["phone", false, "tipe salah", /Nomor HP/],
  ["phone", "07123456789", "awalan salah", /Nomor HP/],
  ["phone", "081234567", "kurang dari 10 digit", /Nomor HP/],
  ["phone", "+6281234567890123", "lebih dari 15 digit", /Nomor HP/],
  ["phone", "+62(812)3456789", "tanda kurung", /Nomor HP/],
  ["employee_number", [], "tipe salah", /NIP/],
  ["employee_number", "a12", "kurang dari 4 karakter", /NIP/],
  ["employee_number", "a".repeat(21), "lebih dari 20 karakter", /NIP/],
  ["employee_number", "ab-12", "tanda hubung", /NIP/],
  ["employee_number", "aß12", "huruf non-ASCII", /NIP/],
  ["contact_email", {}, "tipe salah", /Email kontak/],
  ["contact_email", `${"a".repeat(245)}@contoh.id`, "lebih dari 254 karakter", /Email kontak/],
  ["contact_email", "kasir@toko@contoh.id", "dua tanda @", /Email kontak/],
  ["contact_email", "kasir@toko..contoh.id", "label domain kosong", /Email kontak/],
  ["contact_email", "kasir@contoh", "domain tanpa titik", /Email kontak/],
  ["contact_email", "ka sir@contoh.id", "spasi di tengah", /Email kontak/],
]) {
  test(`create: ${field} dengan ${label} ditolak sebelum RPC atau Auth`, async () => {
    const admin = fakeAdmin();
    const result = await create({
      actorId: ACTOR,
      body: createBody({ [field]: value }),
    }, deps(admin));
    assert.equal(result.status, 400);
    assert.match(result.body.error, message);
    assert.deepEqual(admin.calls, []);
  });
}

test("create: check_employee_exists true bersifat replay tanpa createUser", async () => {
  const admin = fakeAdmin({
    rpc: () => ({ data: true, error: null }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 200);
  assert.equal(result.body.employee.already_exists, true);
  assert.deepEqual(admin.calls.map((call) => call.name), [
    "authorize_employee_creation", "check_employee_exists",
  ]);
});

for (const [step, expectedCalls] of [
  ["check_employee_exists", ["authorize_employee_creation", "check_employee_exists"]],
  ["find_internal_user_by_email", [
    "authorize_employee_creation", "check_employee_exists", "createUser",
    "find_internal_user_by_email",
  ]],
]) {
  test(`create: ${step} gagal, tidak memulai langkah berikutnya`, async () => {
    const admin = fakeAdmin({
      rpc: (name) => name === step
        ? { data: null, error: { code: "XX000", message: "detail berisi PIN" } }
        : { data: false, error: null },
      createUser: () => ({ data: null, error: { code: "email_exists" } }),
    });
    const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
    assert.equal(result.status, 500);
    assert.doesNotMatch(JSON.stringify(result.body), /detail berisi PIN/);
    assert.deepEqual(admin.calls.map((call) => call.name), expectedCalls);
  });
}

for (const mode of ["galat", "exception"]) {
  test(`create: pembersihan ${mode} dicatat tanpa mengubah respons`, async (t) => {
    const log = t.mock.method(console, "error", () => {});
    const admin = fakeAdmin({
      rpc: (name) => name === "create_employee_account"
        ? { data: null, error: { code: "23514", message: "123456" } }
        : { data: false, error: null },
      deleteUser() {
        const message = "123456 emp-x@etoong.internal";
        if (mode === "exception") throw new Error(message);
        return { error: { code: "cleanup_error", message } };
      },
    });
    const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
    assert.deepEqual(result, { status: 400, body: { error: "Permintaan tidak valid" } });
    assert.deepEqual(admin.calls.filter((call) => call.kind === "deleteUser").map((call) => call.payload), [AUTH]);
    assert.deepEqual(log.mock.calls.map((call) => call.arguments), [["employee_auth_cleanup_failed"]]);
  });
}

for (const [name, handler, rpcName] of [
  ["deactivate", deactivate, "deactivate_employee_account"],
  ["activate", activate, "activate_employee_account"],
  ["migrate", migrate, "employee_link_state"],
]) {
  for (const [actor, databaseMessage] of [
    ["00000000-0000-0000-0000-000000000003", "Tidak punya staff.manage"],
    [ACTOR, "Manajer tidak boleh mengelola target Manajer atau Owner"],
  ]) {
    test(`${name}: ${databaseMessage}, tanpa panggilan Auth`, async () => {
      const admin = fakeAdmin({
        rpc: () => ({ data: null, error: { code: "42501", message: databaseMessage } }),
      });
      const result = await handler({ actorId: actor, body: createBody() }, deps(admin));
      assert.deepEqual(result, { status: 403, body: { error: "Akses ditolak" } });
      assert.deepEqual(admin.calls, [{
        kind: "rpc", name: rpcName,
        payload: { p_actor: actor, p_employee_id: EMP, p_store_id: STORE },
      }]);
    });
  }
}

test("create: akun Auth yatim internal dipakai ulang", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "find_internal_user_by_email") {
        return { data: { user_id: AUTH, is_internal: true }, error: null };
      }
      return { data: { employee_id: EMP }, error: null };
    },
    createUser: () => ({
      data: null,
      error: { message: "User already registered" },
    }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 200);
  assert.equal(admin.calls.filter((c) => c.kind === "deleteUser").length, 0);
  const rpc = admin.calls.find((c) => c.name === "create_employee_account");
  assert.equal(rpc.payload.p_auth_user_id, AUTH);
});

test("create: email bentrok milik akun non-internal ditolak", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "find_internal_user_by_email") {
        return { data: { user_id: AUTH, is_internal: false }, error: null };
      }
      return { data: null, error: null };
    },
    createUser: () => ({
      data: null,
      error: { message: "User already registered" },
    }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 409);
  assert.equal(admin.calls.filter((c) => c.kind === "updateUserById").length, 0);
});

test("create: kegagalan createUser tidak memicu kompensasi", async () => {
  const admin = fakeAdmin({
    rpc: () => ({ data: false, error: null }),
    createUser: () => ({ data: null, error: { message: "boom" } }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 400);
  assert.equal(admin.calls.filter((c) => c.kind === "deleteUser").length, 0);
});

test("create: kegagalan set app_metadata menghapus akun baru", async () => {
  const admin = fakeAdmin({
    rpc: () => ({ data: false, error: null }),
    updateUserById: () => ({ error: { message: "boom" } }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 500);
  assert.equal(admin.calls.filter((c) => c.kind === "deleteUser").length, 1);
});

test("create: kegagalan RPC menghapus akun baru dan memetakan kode", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "create_employee_account") {
        return { data: null, error: { code: "42501", message: "raw db text" } };
      }
      return { data: null, error: null };
    },
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.equal(result.status, 403);
  assert.equal(result.body.error, "Akses ditolak");
  assert.ok(!JSON.stringify(result.body).includes("raw db text"));
  assert.equal(admin.calls.filter((c) => c.kind === "deleteUser").length, 1);
});

test("create: NIP ganda dari RPC memberi pesan khusus dan menghapus akun baru", async () => {
  const admin = fakeAdmin({
    rpc: (name) => name === "create_employee_account"
      ? { data: null, error: { code: "23514", message: "NIP sudah dipakai karyawan lain." } }
      : { data: false, error: null },
  });
  const result = await create({
    actorId: ACTOR,
    body: createBody({ employee_number: "AB12" }),
  }, deps(admin));
  assert.deepEqual(result, {
    status: 400,
    body: { error: "NIP sudah dipakai karyawan lain." },
  });
  assert.deepEqual(
    admin.calls.filter((call) => call.kind === "deleteUser").map((call) => call.payload),
    [AUTH],
  );
});

test("create: bukti PIN yang ditolak tidak menghapus akun internal yang dipakai ulang", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      switch (name) {
        case "authorize_employee_creation":
          return { data: null, error: null };
        case "check_employee_exists":
          return { data: false, error: null };
        case "find_internal_user_by_email":
          return { data: { user_id: AUTH, is_internal: true }, error: null };
        case "create_employee_account":
          return { data: null, error: { code: "42501", message: "Bukti reset_pin tidak ada" } };
        default:
          assert.fail(`RPC tak terduga: ${name}`);
      }
    },
    createUser: () => ({ data: null, error: { code: "email_exists" } }),
  });
  const result = await create({ actorId: ACTOR, body: createBody() }, deps(admin));
  assert.deepEqual(result, { status: 403, body: { error: "Akses ditolak" } });
  assert.ok(!admin.calls.some((call) => call.kind === "deleteUser"));
});

test("create: initial_pin kosong memakai 123456 dan p_is_default true", async () => {
  const hashed = [];
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "create_employee_account") {
        return { data: { employee_id: EMP }, error: null };
      }
      return { data: null, error: null };
    },
  });
  const result = await create(
    { actorId: ACTOR, body: createBody({ initial_pin: undefined }) },
    { admin, hashPin: async (pin) => { hashed.push(pin); return "hashed"; } },
  );
  assert.equal(result.status, 200);
  assert.deepEqual(hashed, ["123456"]);
  const rpc = admin.calls.find((call) => call.name === "create_employee_account");
  assert.equal(rpc.payload.p_is_default, true);
  assert.ok(!JSON.stringify(result.body).includes("123456"));
});

test("create: PIN ketikan Owner tidak ditandai bawaan", async () => {
  const hashed = [];
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "check_employee_exists") return { data: false, error: null };
      if (name === "create_employee_account") {
        return { data: { employee_id: EMP }, error: null };
      }
      return { data: null, error: null };
    },
  });
  await create(
    { actorId: ACTOR, body: createBody({ initial_pin: "246810" }) },
    { admin, hashPin: async (pin) => { hashed.push(pin); return "hashed"; } },
  );
  assert.deepEqual(hashed, ["246810"]);
  const rpc = admin.calls.find((call) => call.name === "create_employee_account");
  assert.equal(rpc.payload.p_is_default, false);
});

test("create: PIN lemah ketikan Owner ditolak sebelum Auth", async () => {
  const admin = fakeAdmin();
  const result = await create(
    { actorId: ACTOR, body: createBody({ initial_pin: "123456" }) },
    deps(admin),
  );
  assert.equal(result.status, 400);
  assert.match(result.body.error, /terlalu mudah/i);
  assert.equal(admin.calls.length, 0);
});

test("create: validasi klien menolak PIN dan employee_id salah", async () => {
  const admin = fakeAdmin();
  const badPin = await create(
    { actorId: ACTOR, body: createBody({ initial_pin: "12" }) },
    deps(admin),
  );
  const badId = await create(
    { actorId: ACTOR, body: createBody({ employee_id: "x" }) },
    deps(admin),
  );
  assert.equal(badPin.status, 400);
  assert.equal(badId.status, 400);
});

for (const [name, handler] of [["create", create], ["migrate", migrate]]) {
  test(`${name}: hash gagal menghapus hanya akun baru`, async () => {
    const admin = fakeAdmin({
      rpc: (name) => ({
        data: name === "employee_link_state"
          ? { already_linked: false, name: "Karyawan" }
          : false,
        error: null,
      }),
    });
    const result = await handler({ actorId: ACTOR, body: createBody() }, {
      admin,
      hashPin: async () => { throw new Error("detail sintetis"); },
    });
    assert.equal(result.status, 500);
    assert.deepEqual(
      admin.calls.filter((call) => call.kind === "deleteUser").map((call) => call.payload),
      [AUTH],
    );
    assert.doesNotMatch(JSON.stringify(result.body), /detail sintetis/);
  });
}

test("migrate: izin diperiksa sebelum data karyawan dibaca", async () => {
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "employee_link_state") {
        return { data: null, error: { code: "42501", message: "raw" } };
      }
      return { data: null, error: null };
    },
  });
  const result = await migrate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP, initial_pin: "246810" } },
    deps(admin),
  );
  assert.equal(result.status, 403);
  assert.deepEqual(admin.calls.map((c) => c.name), ["employee_link_state"]);
  assert.equal(admin.calls.filter((c) => c.kind === "createUser").length, 0);
});

test("migrate: already_linked baru dijawab setelah izin lolos", async () => {
  const admin = fakeAdmin({
    rpc: (name) => {
      if (name === "employee_link_state") {
        return { data: { already_linked: true, name: "Lama" }, error: null };
      }
      return { data: null, error: null };
    },
  });
  const result = await migrate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP, initial_pin: "246810" } },
    deps(admin),
  );
  assert.equal(result.status, 200);
  assert.equal(result.body.already_linked, true);
  assert.equal(admin.calls.filter((c) => c.kind === "createUser").length, 0);
});

test("migrate: initial_pin kosong memakai 123456 dan p_is_default true", async () => {
  const hashed = [];
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "employee_link_state") {
        return { data: { already_linked: false, name: "Lama" }, error: null };
      }
      if (name === "link_employee_account") {
        return { data: { employee_id: EMP }, error: null };
      }
      return { data: null, error: null };
    },
  });
  const result = await migrate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP } },
    { admin, hashPin: async (pin) => { hashed.push(pin); return "hashed"; } },
  );
  assert.equal(result.status, 200);
  assert.deepEqual(hashed, ["123456"]);
  const rpc = admin.calls.find((call) => call.name === "link_employee_account");
  assert.equal(rpc.payload.p_is_default, true);
});

test("migrate: PIN lemah ketikan Owner ditolak sebelum RPC", async () => {
  const admin = fakeAdmin();
  const result = await migrate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP, initial_pin: "123456" } },
    deps(admin),
  );
  assert.equal(result.status, 400);
  assert.match(result.body.error, /terlalu mudah/i);
  assert.equal(admin.calls.length, 0);
});

test("migrate: kegagalan link menghapus akun baru", async () => {
  const admin = fakeAdmin({
    rpc(name) {
      if (name === "employee_link_state") {
        return { data: { already_linked: false, name: "Lama" }, error: null };
      }
      if (name === "link_employee_account") {
        return { data: null, error: { code: "P0002", message: "raw" } };
      }
      return { data: null, error: null };
    },
  });
  const result = await migrate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP, initial_pin: "246810" } },
    deps(admin),
  );
  assert.equal(result.status, 404);
  assert.equal(admin.calls.filter((c) => c.kind === "deleteUser").length, 1);
  assert.ok(!JSON.stringify(result.body).includes("@etoong.internal"));
});

test("deactivate: mencabut sesi tanpa meminta PIN", async () => {
  const admin = fakeAdmin({
    rpc: (name) => {
      assert.equal(name, "deactivate_employee_account");
      return { data: { user_id: AUTH, is_active: false }, error: null };
    },
  });
  const result = await deactivate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP } },
    { admin },
  );
  assert.equal(result.status, 200);
  const ban = admin.calls.find((c) => c.kind === "updateUserById");
  assert.equal(ban.payload.attrs.ban_duration, "876000h");
});

test("activate: membuka sesi tanpa meminta PIN", async () => {
  const admin = fakeAdmin({
    rpc: (name) => {
      assert.equal(name, "activate_employee_account");
      return { data: { user_id: AUTH, is_active: true }, error: null };
    },
  });
  const result = await activate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP } },
    { admin },
  );
  assert.equal(result.status, 200);
  const unban = admin.calls.find((c) => c.kind === "updateUserById");
  assert.equal(unban.payload.attrs.ban_duration, "none");
});

test("deactivate: galat DB dipetakan generik", async () => {
  const admin = fakeAdmin({
    rpc: () => ({ data: null, error: { code: "23505", message: "duplicate key value" } }),
  });
  const result = await deactivate(
    { actorId: ACTOR, body: { store_id: STORE, employee_id: EMP } },
    { admin },
  );
  assert.equal(result.status, 409);
  assert.equal(result.body.error, "Data sudah ada");
});

test("edge: OPTIONS, metode salah, dan JWT tidak valid", async () => {
  const edge = createEdge({
    loadEnv: () => ({ url: "http://x", serviceRoleKey: "s", anonKey: "a" }),
    verifyCaller: async () => null,
    handle: async () => ({ status: 200, body: { ok: true } }),
  });

  const options = await edge(new Request("http://x", { method: "OPTIONS" }));
  assert.equal(options.status, 200);

  const get = await edge(new Request("http://x", { method: "GET" }));
  assert.equal(get.status, 405);

  const noJwt = await edge(new Request("http://x", { method: "POST" }));
  assert.equal(noJwt.status, 401);
  assert.equal((await noJwt.json()).error, "Tidak terautentikasi");
});
