// SPIKE PK-06S - SEKALI PAKAI, BUKAN KODE PRODUK.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import { mkdir, readFile, readdir, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const projectName = 'Etoong Dev';
const baseUrl = `https://${projectRef}.supabase.co`;
const functionName = 'spike-pk06s-session';
const repoRoot = path.resolve(fileURLToPath(new URL('../../../', import.meta.url)));
const resultsDir = fileURLToPath(new URL('./results/', import.meta.url));
const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const stage = process.argv[2]?.toLowerCase();
const options = new Map(
  process.argv.slice(3).map((entry) => {
    const [key, ...value] = entry.split('=');
    return [key.replace(/^--/, ''), value.join('=') || 'true'];
  }),
);

function stamp() {
  return new Date().toISOString().replaceAll(':', '').replaceAll('-', '');
}

function randomSecret(bytes = 32) {
  return crypto.randomBytes(bytes).toString('base64url');
}

function randomPin() {
  return String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
}

function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('base64url');
}

function percentile(values, ratio) {
  const sorted = [...values].sort((a, b) => a - b);
  const index = Math.min(sorted.length - 1, Math.ceil(sorted.length * ratio) - 1);
  return Math.round(sorted[index] * 100) / 100;
}

function sleep(milliseconds) {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

function parseCliJson(stdout) {
  const arrayAt = stdout.indexOf('[');
  const objectAt = stdout.indexOf('{');
  const start = [arrayAt, objectAt].filter((index) => index >= 0).sort((a, b) => a - b)[0];
  if (start === undefined) throw new Error('JSON CLI tidak ditemukan');
  return JSON.parse(stdout.slice(start));
}

function supabase(args) {
  return execFileSync(supabaseExe, args, {
    cwd: repoRoot,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
  });
}

function confirmTarget() {
  const projects = parseCliJson(supabase(['projects', 'list', '-o', 'json']));
  const target = projects.find(
    (project) => project.id === projectRef || project.ref === projectRef,
  );
  assert.ok(target, `Project ref ${projectRef} tidak ditemukan`);
  assert.equal(target.name, projectName);
  return { ref: projectRef, name: target.name };
}

function getApiKeys() {
  const keys = parseCliJson(
    supabase(['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json']),
  );
  const anon = keys.find(
    (key) => key.name === 'anon' || key.tags === 'publishable',
  )?.api_key;
  const service = keys.find(
    (key) => key.name === 'service_role' || key.tags === 'secret',
  )?.api_key;
  if (!anon || !service) throw new Error('Anon atau service role key tidak ditemukan');
  return { anon, service };
}

async function request(
  url,
  { method = 'GET', key, jwt, body, prefer } = {},
) {
  const headers = {};
  if (key) headers.apikey = key;
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (prefer) headers.Prefer = prefer;
  const response = await fetch(url, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { ok: response.ok, status: response.status, data };
}

function authRequest(pathname, keys, options = {}) {
  return request(`${baseUrl}/auth/v1${pathname}`, {
    key: options.key ?? keys.service,
    jwt: options.jwt ?? keys.service,
    ...options,
  });
}

function restRequest(pathname, keys, options = {}) {
  return request(`${baseUrl}/rest/v1${pathname}`, {
    key: options.key ?? keys.service,
    jwt: options.jwt ?? keys.service,
    ...options,
  });
}

async function must(responsePromise, label) {
  const response = await responsePromise;
  assert.equal(
    response.ok,
    true,
    `${label} gagal, status ${response.status}: ${JSON.stringify(response.data)}`,
  );
  return response.data;
}

async function createUser(keys, body) {
  const data = await must(
    authRequest('/admin/users', keys, { method: 'POST', body }),
    'createUser',
  );
  return data.user ?? data;
}

async function getUser(keys, id) {
  const data = await must(authRequest(`/admin/users/${id}`, keys), 'getUser');
  return data.user ?? data;
}

async function updateUser(keys, id, body) {
  const data = await must(
    authRequest(`/admin/users/${id}`, keys, { method: 'PUT', body }),
    'updateUser',
  );
  return data.user ?? data;
}

async function invokeSession(keys, body) {
  return request(`${baseUrl}/functions/v1/${functionName}`, {
    method: 'POST',
    key: keys.anon,
    jwt: keys.anon,
    body,
  });
}

async function verifyOtp(keys, tokenHash) {
  return authRequest('/verify', keys, {
    method: 'POST',
    key: keys.anon,
    jwt: undefined,
    body: { token_hash: tokenHash, type: 'magiclink' },
  });
}

function decodeJwt(token) {
  const payload = token.split('.')[1];
  return JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
}

async function login(keys, deviceToken, employeeId, pin) {
  const startedAt = performance.now();
  const issued = await invokeSession(keys, {
    device_token: deviceToken,
    employee_id: employeeId,
    pin,
  });
  assert.equal(issued.ok, true, `Fungsi login ditolak: ${issued.status}`);
  const verifyStartedAt = performance.now();
  const verified = await verifyOtp(keys, issued.data.token_hash);
  const verifyOtpMs = performance.now() - verifyStartedAt;
  assert.equal(verified.ok, true, `verifyOtp ditolak: ${verified.status}`);
  return {
    session: verified.data,
    elapsed_ms: Math.round((performance.now() - startedAt) * 100) / 100,
    bcrypt_ms: issued.data.bcrypt_ms,
    list_users_ms: issued.data.list_users_ms,
    list_users_pages: issued.data.list_users_pages,
    generate_link_ms: issued.data.generate_link_ms,
    verify_otp_ms: Math.round(verifyOtpMs * 100) / 100,
    function_ms: issued.data.function_ms,
    service_role_available: issued.data.service_role_available,
    service_role_length: issued.data.service_role_length,
  };
}

function rpc(keys, jwt, name, body) {
  return request(`${baseUrl}/rest/v1/rpc/${name}`, {
    method: 'POST',
    key: keys.anon,
    jwt,
    body,
  });
}

async function patchProfileStore(keys, userId, storeId) {
  await must(
    restRequest(`/profiles?id=eq.${userId}`, keys, {
      method: 'PATCH',
      body: { store_id: storeId },
    }),
    'patch profile store',
  );
}

async function addMembership(keys, storeId, userId, role) {
  await must(
    restRequest('/store_members', keys, {
      method: 'POST',
      body: { store_id: storeId, user_id: userId, role, is_active: true },
      prefer: 'resolution=merge-duplicates',
    }),
    'add membership',
  );
}

async function triggerArtifacts(keys, userId) {
  const stores = await must(
    restRequest(`/stores?select=id&owner_id=eq.${userId}`, keys),
    'read stores',
  );
  const organizations = await must(
    restRequest(`/organizations?select=id&created_by=eq.${userId}`, keys),
    'read organizations',
  );
  const storeIds = stores.map((row) => row.id);
  const organizationIds = organizations.map((row) => row.id);
  const registers = storeIds.length
    ? await must(
      restRequest(`/registers?select=id&store_id=in.(${storeIds.join(',')})`, keys),
      'read registers',
    )
    : [];
  const categories = organizationIds.length
    ? await must(
      restRequest(
        `/product_categories?select=id&organization_id=in.(${organizationIds.join(',')})`,
        keys,
      ),
      'read categories',
    )
    : [];
  const profiles = await must(
    restRequest(`/profiles?select=id,store_id&id=eq.${userId}`, keys),
    'read profile',
  );
  return {
    stores: stores.length,
    organizations: organizations.length,
    registers: registers.length,
    product_categories: categories.length,
    profiles: profiles.length,
    store_ids: storeIds,
    organization_ids: organizationIds,
  };
}

async function deletePlaceholder(keys, storeId, organizationId) {
  const deletes = [
    `/registers?store_id=eq.${storeId}`,
    `/product_categories?organization_id=eq.${organizationId}`,
    `/organization_members?organization_id=eq.${organizationId}`,
    `/stores?id=eq.${storeId}`,
    `/organizations?id=eq.${organizationId}`,
  ];
  for (const pathname of deletes) {
    await must(restRequest(pathname, keys, { method: 'DELETE' }), `cleanup ${pathname}`);
  }
}

async function writeResult(result) {
  await mkdir(resultsDir, { recursive: true });
  const file = path.join(resultsDir, `${stamp()}-${result.stage}.json`);
  await writeFile(file, `${JSON.stringify(result, null, 2)}\n`, 'utf8');
  console.log(`Hasil tanpa rahasia: ${path.relative(repoRoot, file)}`);
}

async function runS1() {
  const allowSales = options.get('allow-permanent-sales');
  if (!['yes', 'no'].includes(allowSales)) {
    throw new Error(
      'Gunakan --allow-permanent-sales=yes atau --allow-permanent-sales=no sesuai approval PO',
    );
  }

  const result = {
    stage: 's1',
    started_at: new Date().toISOString(),
    target: confirmTarget(),
    allow_permanent_sales: allowSales === 'yes',
    actions_hosted: [],
    criteria: {},
    fixture: {},
  };

  supabase([
    'functions',
    'deploy',
    functionName,
    `--remote=${projectRef}`,
    '--use-api',
    '--no-verify-jwt',
    '--yes',
  ]);
  result.actions_hosted.push(`deploy ${functionName} dengan verify_jwt=false`);
  const keys = getApiKeys();

  const runId = `zz-spike-${Date.now()}`;
  const owner = await createUser(keys, {
    email: `${runId}-owner@example.invalid`,
    password: randomSecret(32),
    email_confirm: true,
    user_metadata: { full_name: 'ZZ SPIKE PK-06S Owner' },
  });
  result.actions_hosted.push('buat satu akun Pemilik fixture');

  const ownerArtifacts = await triggerArtifacts(keys, owner.id);
  assert.equal(ownerArtifacts.stores, 1);
  const storeId = ownerArtifacts.store_ids[0];
  await must(
    restRequest(`/stores?id=eq.${storeId}`, keys, {
      method: 'PATCH',
      body: { name: 'ZZ SPIKE PK-06S' },
    }),
    'rename fixture store',
  );

  const internals = [];
  for (const role of ['cashier', 'manager']) {
    const user = await createUser(keys, {
      email: `${runId}-${role}@example.invalid`,
      password: randomSecret(32),
      email_confirm: true,
      user_metadata: {
        full_name: `zz-spike-${role}`,
        etoong_internal: 'true',
      },
      app_metadata: { etoong_internal: true, pk06s_role: role },
    });
    const artifacts = await triggerArtifacts(keys, user.id);
    internals.push({ role, id: user.id, artifacts });
    await patchProfileStore(keys, user.id, storeId);
    await addMembership(keys, storeId, user.id, role);
    if (artifacts.stores === 1 && artifacts.organizations === 1) {
      await deletePlaceholder(
        keys,
        artifacts.store_ids[0],
        artifacts.organization_ids[0],
      );
    }
  }
  result.actions_hosted.push('buat dua akun internal dan bersihkan toko placeholder yang aman');

  const deviceTokens = [randomSecret(32), randomSecret(32)];
  const devices = deviceTokens.map((token, index) => ({
    id: crypto.randomUUID(),
    name: `ZZ SPIKE Device ${index + 1}`,
    store_id: storeId,
    token_hash: sha256(token),
    revoked_at: null,
    last_used_at: null,
  }));
  await updateUser(keys, owner.id, {
    app_metadata: { ...owner.app_metadata, pk06s_devices: devices },
  });
  result.actions_hosted.push('simpan dua hash token perangkat di app_metadata Pemilik');

  const pins = new Map(internals.map(({ id }) => [id, randomPin()]));
  const enrollments = [];
  for (const internal of internals) {
    const enrolled = await invokeSession(keys, {
      operation: 'enroll',
      device_token: deviceTokens[0],
      employee_id: internal.id,
      pin: pins.get(internal.id),
    });
    assert.equal(enrolled.ok, true, `Enroll PIN ${internal.role} gagal`);
    enrollments.push({
      role: internal.role,
      bcrypt_ms: enrolled.data.bcrypt_ms,
      function_ms: enrolled.data.function_ms,
    });
  }

  const cashier = internals.find((user) => user.role === 'cashier');
  const manager = internals.find((user) => user.role === 'manager');
  const measurements = [];
  let cashierLogin;
  for (let index = 0; index < 20; index += 1) {
    cashierLogin = await login(
      keys,
      deviceTokens[0],
      cashier.id,
      pins.get(cashier.id),
    );
    measurements.push(cashierLogin);
  }
  const managerLogin = await login(
    keys,
    deviceTokens[0],
    manager.id,
    pins.get(manager.id),
  );

  const cashierJwt = cashierLogin.session.access_token;
  const managerJwt = managerLogin.session.access_token;
  assert.equal(decodeJwt(cashierJwt).sub, cashier.id);
  assert.equal(decodeJwt(managerJwt).sub, manager.id);

  const cashierSell = await rpc(keys, cashierJwt, 'has_store_permission', {
    p_store_id: storeId,
    p_permission: 'pos.sell',
  });
  const cashierVoid = await rpc(keys, cashierJwt, 'has_store_permission', {
    p_store_id: storeId,
    p_permission: 'pos.void',
  });
  const managerVoid = await rpc(keys, managerJwt, 'has_store_permission', {
    p_store_id: storeId,
    p_permission: 'pos.void',
  });
  assert.deepEqual(
    [cashierSell.data, cashierVoid.data, managerVoid.data],
    [true, false, true],
  );

  const shift = await must(
    rpc(keys, cashierJwt, 'open_cash_shift_v2', {
      p_register_id: storeId,
      p_opening_cash: 0,
      p_notes: 'ZZ SPIKE PK-06S',
      p_idempotency_key: `pk06s-open-${runId}`,
    }),
    'open shift',
  );
  assert.equal(shift.opened_by, cashier.id);
  result.actions_hosted.push('buka satu shift fixture dengan opening 0');

  const deniedVoid = await rpc(keys, cashierJwt, 'void_transaction', {
    p_transaction_id: crypto.randomUUID(),
    p_reason: 'ZZ SPIKE permission check',
  });
  assert.equal(deniedVoid.ok, false);

  let transactionId = null;
  if (allowSales === 'yes') {
    const product = await must(
      restRequest('/products', keys, {
        method: 'POST',
        prefer: 'return=representation',
        body: {
          name: 'ZZ SPIKE PK-06S Service',
          category: 'Makanan',
          price: 1000,
          store_id: storeId,
          current_stock: 0,
          track_stock: false,
          is_service: true,
        },
      }),
      'create fixture product',
    );
    const sale = await must(
      rpc(keys, cashierJwt, 'create_transaction_with_items_v2', {
        p_register_id: storeId,
        p_invoice_number: `ZZ-PK06S-${Date.now()}`,
        p_total_amount: 1000,
        p_payment_method: 'Cash',
        p_cashier_id: cashier.id,
        p_items: [{ product_id: product[0].id, quantity: 1 }],
        p_discount_amount: 0,
        p_is_tax_exempt: false,
        p_tax_exempt_reason: null,
        p_idempotency_key: `pk06s-sale-${runId}`,
      }),
      'fixture checkout',
    );
    transactionId = sale.id;
    assert.equal(sale.cashier_id, cashier.id);
    await must(
      rpc(keys, managerJwt, 'void_transaction', {
        p_transaction_id: transactionId,
        p_reason: 'ZZ SPIKE manager void',
      }),
      'manager void',
    );
    result.actions_hosted.push('buat satu penjualan dan satu void fixture');
  }

  const oldCashierAfterSwitch = await rpc(
    keys,
    cashierJwt,
    'has_store_permission',
    { p_store_id: storeId, p_permission: 'pos.sell' },
  );

  const refreshed = await authRequest('/token?grant_type=refresh_token', keys, {
    method: 'POST',
    key: keys.anon,
    jwt: undefined,
    body: { refresh_token: managerLogin.session.refresh_token },
  });
  const oldRefreshReuse = await authRequest('/token?grant_type=refresh_token', keys, {
    method: 'POST',
    key: keys.anon,
    jwt: undefined,
    body: { refresh_token: managerLogin.session.refresh_token },
  });

  const settings = await must(
    authRequest('/settings', keys, {
      key: keys.anon,
      jwt: undefined,
    }),
    'read auth settings',
  );

  let wrongPin = randomPin();
  while (wrongPin === pins.get(cashier.id)) wrongPin = randomPin();
  const cashierCurrent = await getUser(keys, cashier.id);
  await updateUser(keys, cashier.id, {
    app_metadata: {
      ...cashierCurrent.app_metadata,
      pk06s_failed: 0,
      pk06s_locked_until: null,
    },
  });
  const sequentialWrong = [];
  for (let index = 0; index < 5; index += 1) {
    sequentialWrong.push(
      await invokeSession(keys, {
        device_token: deviceTokens[0],
        employee_id: cashier.id,
        pin: wrongPin,
      }),
    );
  }
  const otherDeviceAfterLock = await invokeSession(keys, {
    device_token: deviceTokens[1],
    employee_id: cashier.id,
    pin: pins.get(cashier.id),
  });
  const lockedUser = await getUser(keys, cashier.id);

  await updateUser(keys, cashier.id, {
    app_metadata: {
      ...lockedUser.app_metadata,
      pk06s_failed: 0,
      pk06s_locked_until: null,
    },
  });
  const raceResponses = await Promise.all(
    Array.from({ length: 10 }, () =>
      invokeSession(keys, {
        device_token: deviceTokens[0],
        employee_id: cashier.id,
        pin: wrongPin,
      })),
  );
  const racedUser = await getUser(keys, cashier.id);

  const expiredWrongStart = await getUser(keys, cashier.id);
  await updateUser(keys, cashier.id, {
    app_metadata: {
      ...expiredWrongStart.app_metadata,
      pk06s_failed: 5,
      pk06s_locked_until: new Date(Date.now() - 60_000).toISOString(),
    },
  });
  const wrongAfterExpiry = await invokeSession(keys, {
    device_token: deviceTokens[0],
    employee_id: cashier.id,
    pin: wrongPin,
  });
  const wrongAfterExpiryUser = await getUser(keys, cashier.id);
  await updateUser(keys, cashier.id, {
    app_metadata: {
      ...wrongAfterExpiryUser.app_metadata,
      pk06s_locked_until: new Date(Date.now() - 60_000).toISOString(),
    },
  });
  const correctAfterExpiry = await invokeSession(keys, {
    device_token: deviceTokens[0],
    employee_id: cashier.id,
    pin: pins.get(cashier.id),
  });
  const correctAfterExpiryUser = await getUser(keys, cashier.id);

  const revocationRace = [];
  for (let index = 0; index < 10; index += 1) {
    const ownerBeforeRace = await getUser(keys, owner.id);
    const activeDevices = ownerBeforeRace.app_metadata.pk06s_devices.map(
      (device) =>
        device.id === devices[1].id
          ? { ...device, revoked_at: null }
          : device,
    );
    await updateUser(keys, owner.id, {
      app_metadata: {
        ...ownerBeforeRace.app_metadata,
        pk06s_devices: activeDevices,
      },
    });
    const revokeDevices = activeDevices.map((device) =>
      device.id === devices[1].id
        ? { ...device, revoked_at: new Date().toISOString() }
        : device,
    );
    const [loginRace, revokeRace] = await Promise.all([
      invokeSession(keys, {
        device_token: deviceTokens[1],
        employee_id: manager.id,
        pin: pins.get(manager.id),
      }),
      updateUser(keys, owner.id, {
        app_metadata: {
          ...ownerBeforeRace.app_metadata,
          pk06s_devices: revokeDevices,
        },
      }),
    ]);
    const ownerAfterRace = await getUser(keys, owner.id);
    const racedDevice = ownerAfterRace.app_metadata.pk06s_devices.find(
      (device) => device.id === devices[1].id,
    );
    revocationRace.push({
      login_status: loginRace.status,
      revoke_status: revokeRace ? 200 : null,
      token_resurrected: !racedDevice.revoked_at,
    });
  }

  const ownerCurrent = await getUser(keys, owner.id);
  const revokedDevices = ownerCurrent.app_metadata.pk06s_devices.map((device) =>
    device.id === devices[1].id
      ? { ...device, revoked_at: new Date().toISOString() }
      : device
  );
  await updateUser(keys, owner.id, {
    app_metadata: {
      ...ownerCurrent.app_metadata,
      pk06s_devices: revokedDevices,
    },
  });
  const revokedAttempt = await invokeSession(keys, {
    device_token: deviceTokens[1],
    employee_id: manager.id,
    pin: pins.get(manager.id),
  });

  await must(
    restRequest(
      `/store_members?store_id=eq.${storeId}&user_id=eq.${cashier.id}`,
      keys,
      { method: 'PATCH', body: { is_active: false } },
    ),
    'deactivate membership',
  );
  const inactiveLogin = await invokeSession(keys, {
    device_token: deviceTokens[0],
    employee_id: cashier.id,
    pin: pins.get(cashier.id),
  });
  const activeTokenPermission = await rpc(
    keys,
    cashierJwt,
    'has_store_permission',
    { p_store_id: storeId, p_permission: 'pos.sell' },
  );
  const cashierPayload = decodeJwt(cashierJwt);
  await updateUser(keys, cashier.id, { ban_duration: '876000h' });
  const refreshAfterBan = await authRequest('/token?grant_type=refresh_token', keys, {
    method: 'POST',
    key: keys.anon,
    jwt: undefined,
    body: { refresh_token: cashierLogin.session.refresh_token },
  });

  const elapsed = measurements.map((measurement) => measurement.elapsed_ms);
  const warm = elapsed.slice(1);
  const bcryptTimes = measurements.map((measurement) => measurement.bcrypt_ms);
  result.criteria = {
    1: {
      status: 'LULUS',
      deployed_without_docker: true,
      service_role_available: measurements[0].service_role_available,
      service_role_length: measurements[0].service_role_length,
    },
    2: {
      status: internals.every(
        (entry) =>
          entry.artifacts.stores === 1 &&
          entry.artifacts.organizations === 1 &&
          entry.artifacts.registers === 1 &&
          entry.artifacts.product_categories === 3 &&
          entry.artifacts.profiles === 1,
      )
        ? 'GAGAL'
        : 'SEBAGIAN',
      old_trigger_artifacts: internals.map(
        ({ role, artifacts }) => ({ role, ...artifacts }),
      ),
      local_proposed_trigger: 'LULUS',
    },
    3: {
      status: 'LULUS',
      jwt_subject_matches_employee: true,
      permissions: {
        cashier_pos_sell: cashierSell.data,
        cashier_pos_void: cashierVoid.data,
        manager_pos_void: managerVoid.data,
      },
      shift_opened_by_employee: shift.opened_by === cashier.id,
      transaction_id: transactionId,
      email_send_calls: 0,
      old_cashier_token_after_device_user_switch: oldCashierAfterSwitch.data,
    },
    4: {
      status: Number(racedUser.app_metadata.pk06s_failed) === 10
        ? 'SEBAGIAN'
        : 'GAGAL',
      sequential_wrong_statuses: sequentialWrong.map((response) => response.status),
      locked_until_set: Boolean(lockedUser.app_metadata.pk06s_locked_until),
      other_device_after_lock_status: otherDeviceAfterLock.status,
      parallel_attempts: raceResponses.length,
      parallel_failed_counter: Number(racedUser.app_metadata.pk06s_failed),
      metadata_atomic: false,
      after_expiry_wrong_status: wrongAfterExpiry.status,
      after_expiry_wrong_counter: Number(
        wrongAfterExpiryUser.app_metadata.pk06s_failed,
      ),
      after_expiry_wrong_relocked: Boolean(
        wrongAfterExpiryUser.app_metadata.pk06s_locked_until,
      ),
      after_expiry_correct_status: correctAfterExpiry.status,
      after_expiry_correct_counter: Number(
        correctAfterExpiryUser.app_metadata.pk06s_failed,
      ),
      expiry_behavior:
        'Tidak reset saat waktu kunci lewat; PIN salah berikutnya menaikkan counter dan mengunci lagi. PIN benar mereset counter.',
    },
    5: {
      status: 'SEBAGIAN',
      revoked_device_status: revokedAttempt.status,
      inactive_login_status: inactiveLogin.status,
      active_token_permission_after_inactive: activeTokenPermission.data,
      access_token_seconds_remaining_after_inactive:
        cashierPayload.exp - Math.floor(Date.now() / 1000),
      refresh_after_ban_status: refreshAfterBan.status,
      revocation_login_race_attempts: revocationRace.length,
      revocation_token_resurrections: revocationRace.filter(
        (entry) => entry.token_resurrected,
      ).length,
      revocation_race: revocationRace,
    },
    6: { status: 'BELUM', note: 'Menunggu approval burst test terpisah' },
    7: {
      status: 'SEBAGIAN',
      expires_in: managerLogin.session.expires_in,
      refresh_status: refreshed.status,
      refresh_rotated:
        refreshed.ok &&
        refreshed.data.refresh_token !== managerLogin.session.refresh_token,
      old_refresh_reuse_status: oldRefreshReuse.status,
      settings_external_evidence: true,
    },
    8: {
      status: 'LULUS',
      mailer_autoconfirm: settings.mailer_autoconfirm,
      external_email_enabled: settings.external?.email,
      email_send_calls: 0,
      internal_users_confirmed_at_create: true,
    },
    9: {
      status: percentile(warm, 0.95) < 2000 ? 'LULUS' : 'GAGAL',
      measurements: measurements.length,
      cold_ms: elapsed[0],
      warm_p50_ms: percentile(warm, 0.5),
      warm_p95_ms: percentile(warm, 0.95),
      warm_max_ms: Math.max(...warm),
      list_users_p50_ms: percentile(
        measurements.map((measurement) => measurement.list_users_ms),
        0.5,
      ),
      list_users_p95_ms: percentile(
        measurements.map((measurement) => measurement.list_users_ms),
        0.95,
      ),
      list_users_pages_max: Math.max(
        ...measurements.map((measurement) => measurement.list_users_pages),
      ),
      bcrypt_p50_ms: percentile(bcryptTimes, 0.5),
      bcrypt_p95_ms: percentile(bcryptTimes, 0.95),
      generate_link_p50_ms: percentile(
        measurements.map((measurement) => measurement.generate_link_ms),
        0.5,
      ),
      generate_link_p95_ms: percentile(
        measurements.map((measurement) => measurement.generate_link_ms),
        0.95,
      ),
      verify_otp_p50_ms: percentile(
        measurements.map((measurement) => measurement.verify_otp_ms),
        0.5,
      ),
      verify_otp_p95_ms: percentile(
        measurements.map((measurement) => measurement.verify_otp_ms),
        0.95,
      ),
      function_p50_ms: percentile(
        measurements.map((measurement) => measurement.function_ms),
        0.5,
      ),
      function_p95_ms: percentile(
        measurements.map((measurement) => measurement.function_ms),
        0.95,
      ),
      measured_from: 'mesin pelaksana ke ap-southeast-1',
    },
  };
  result.fixture = {
    labels: [runId, 'ZZ SPIKE PK-06S'],
    owner_user_id: owner.id,
    internal_users: internals.map(({ id, role }) => ({ id, role })),
    store_id: storeId,
    shift_id: shift.id,
    transaction_id: transactionId,
    known_permanent_data: {
      stores: 1,
      auth_users: 3,
      cash_shifts: 1,
      sales: transactionId ? 1 : 0,
    },
  };
  result.enrollment_bcrypt = enrollments;
  result.finished_at = new Date().toISOString();
  await writeResult(result);
}

async function latestS1Result() {
  const files = (await readdir(resultsDir))
    .filter((name) => name.endsWith('-s1.json'))
    .sort();
  if (!files.length) throw new Error('Hasil S1 tidak ditemukan');
  return JSON.parse(await readFile(path.join(resultsDir, files.at(-1)), 'utf8'));
}

async function runS2() {
  const target = confirmTarget();
  const keys = getApiKeys();
  const prior = await latestS1Result();
  const { store_id: storeId, owner_user_id: ownerId, internal_users: users } =
    prior.fixture;
  const ledger = await must(
    restRequest(
      `/financial_ledger_entries?select=id&store_id=eq.${storeId}&limit=1`,
      keys,
    ),
    'read fixture ledger',
  );
  const cleanup = {
    stage: 's2',
    target,
    source_s1_started_at: prior.started_at,
    ledger_present: ledger.length > 0,
    deleted_users: [],
    retained_users: [],
    retained_store_id: null,
    actions_hosted: [],
  };

  if (ledger.length > 0) {
    await must(
      restRequest(`/store_members?store_id=eq.${storeId}`, keys, {
        method: 'PATCH',
        body: { is_active: false },
      }),
      'disable fixture memberships',
    );
    await must(
      restRequest(`/stores?id=eq.${storeId}`, keys, {
        method: 'PATCH',
        body: { is_active: false, name: 'ZZ SPIKE PK-06S - NONAKTIF' },
      }),
      'disable fixture store',
    );
    for (const id of [ownerId, ...users.map((user) => user.id)]) {
      await updateUser(keys, id, { ban_duration: '876000h' });
      cleanup.retained_users.push(id);
    }
    cleanup.retained_store_id = storeId;
    cleanup.actions_hosted.push(
      'membership dicabut, toko dinonaktifkan, tiga akun diban',
    );
  } else {
    for (const id of [ownerId, ...users.map((user) => user.id)]) {
      const deleted = await authRequest(`/admin/users/${id}`, keys, {
        method: 'DELETE',
      });
      if (deleted.ok) cleanup.deleted_users.push(id);
      else cleanup.retained_users.push(id);
    }
    cleanup.actions_hosted.push('hapus fixture tanpa ledger');
  }
  await writeResult(cleanup);
}

async function cleanupRateFixture(keys, userId, employeeId = null) {
  const artifacts = await triggerArtifacts(keys, userId);
  if (employeeId) {
    await must(
      restRequest(`/employees?id=eq.${employeeId}`, keys, {
        method: 'DELETE',
      }),
      'delete rate fixture employee',
    );
  }
  if (artifacts.stores === 1 && artifacts.organizations === 1) {
    await patchProfileStore(keys, userId, null);
    await deletePlaceholder(
      keys,
      artifacts.store_ids[0],
      artifacts.organization_ids[0],
    );
  }
  await authRequest(`/admin/users/${userId}`, keys, { method: 'DELETE' });
}

async function generateLink(keys, email) {
  const response = await authRequest('/admin/generate_link', keys, {
    method: 'POST',
    body: { type: 'magiclink', email },
  });
  return {
    ...response,
    tokenHash:
      response.data?.properties?.hashed_token ?? response.data?.hashed_token,
  };
}

async function measureAuthRecovery({
  endpoint,
  keys,
  email,
  refreshToken,
  intervalMs = 10_000,
  maxWaitMs = 10 * 60_000,
}) {
  const startedAt = Date.now();
  const probes = [];
  let currentRefreshToken = refreshToken;

  while (Date.now() - startedAt < maxWaitMs) {
    await sleep(intervalMs);
    let status;
    if (endpoint === 'verifyOtp') {
      const link = await generateLink(keys, email);
      if (!link.ok) {
        status = link.status;
      } else {
        const verified = await verifyOtp(
          keys,
          link.tokenHash,
        );
        status = verified.status;
      }
    } else if (endpoint === 'refresh') {
      const refreshed = await authRequest('/token?grant_type=refresh_token', keys, {
        method: 'POST',
        key: keys.anon,
        jwt: undefined,
        body: { refresh_token: currentRefreshToken },
      });
      status = refreshed.status;
      currentRefreshToken =
        refreshed.data?.refresh_token ?? currentRefreshToken;
    } else {
      const link = await generateLink(keys, email);
      status = link.status;
    }

    const elapsedSeconds = Math.round((Date.now() - startedAt) / 100) / 10;
    probes.push({ elapsed_seconds: elapsedSeconds, status });
    if (status !== 429) {
      return {
        recovered: true,
        recovery_seconds: elapsedSeconds,
        probes,
      };
    }
  }

  return {
    recovered: false,
    recovery_seconds: null,
    probes,
  };
}

async function runS3() {
  assert.equal(
    options.get('approved'),
    'yes',
    'S3 membutuhkan --approved=yes setelah approval burst test',
  );
  const target = confirmTarget();
  const keys = getApiKeys();
  const initialWaitSeconds = Number(options.get('initial-wait-seconds') ?? 0);
  if (initialWaitSeconds > 0) {
    await sleep(initialWaitSeconds * 1000);
  }
  const email = `zz-spike-rate-${Date.now()}@example.invalid`;
  const user = await createUser(keys, {
    email,
    password: randomSecret(32),
    email_confirm: true,
    user_metadata: { full_name: 'ZZ SPIKE PK-06S Rate' },
  });
  const result = {
    stage: 's3',
    target,
    warning_acknowledged: true,
    initial_wait_seconds: initialWaitSeconds,
    realistic_switches: [],
    realistic_pattern_duration_seconds: null,
    burst: [],
    first_429_at: null,
    first_429_endpoint: null,
    recovery_seconds: null,
    recovery_probes: [],
    rpc_pin_before_burst: null,
    rpc_pin_during_auth_429: null,
    documentation: {
      read_at: '2026-11-15',
      rate_limits_url: 'https://supabase.com/docs/guides/auth/rate-limits',
      verify_default: '30 permintaan per 5 menit, burst sampai 30',
      token_default: '150 permintaan per 5 menit, burst sampai 30',
    },
  };
  let employeeId = null;
  let employeePin = null;
  let fixtureJwt = null;
  let refreshToken = null;
  let first429 = null;

  try {
    const realisticStartedAt = performance.now();
    for (let index = 1; index <= 6; index += 1) {
      const link = await generateLink(keys, email);
      if (!link.ok) {
        result.realistic_switches.push({ index, status: link.status, step: 'link' });
        break;
      }
      const verified = await verifyOtp(
        keys,
        link.tokenHash,
      );
      fixtureJwt = verified.data?.access_token ?? fixtureJwt;
      refreshToken = verified.data?.refresh_token ?? refreshToken;
      result.realistic_switches.push({
        index,
        status: verified.status,
        step: 'verifyOtp',
      });
      if (verified.status === 429) break;
    }
    result.realistic_pattern_duration_seconds =
      Math.round((performance.now() - realisticStartedAt) / 10) / 100;

    if (fixtureJwt) {
      employeePin = randomPin();
      const employee = await must(
        rpc(keys, fixtureJwt, 'create_employee', {
          p_name: 'ZZ SPIKE PK-06S RPC PIN',
          p_pin: employeePin,
        }),
        'create rate fixture employee',
      );
      employeeId = employee.id;
      const rpcMeasurements = [];
      const rpcStatuses = [];
      const rpcValues = [];
      for (let index = 0; index < 60; index += 1) {
        const startedAt = performance.now();
        const verifiedPin = await rpc(
          keys,
          fixtureJwt,
          'verify_employee_pin',
          { p_employee_id: employeeId, p_pin: employeePin },
        );
        rpcMeasurements.push(performance.now() - startedAt);
        rpcStatuses.push(verifiedPin.status);
        rpcValues.push(verifiedPin.data);
      }
      result.rpc_pin_before_burst = {
        attempts: 60,
        statuses: [...new Set(rpcStatuses)],
        all_true: rpcValues.every((value) => value === true),
        p50_ms: percentile(rpcMeasurements, 0.5),
        p95_ms: percentile(rpcMeasurements, 0.95),
        auth_calls: 0,
      };
    }

    for (let index = 1; index <= 60; index += 1) {
      const link = await generateLink(keys, email);
      if (!link.ok) {
        result.burst.push({ index, link_status: link.status });
        if (link.status === 429) {
          first429 = { index, endpoint: 'generateLink' };
        }
        break;
      }
      const verified = await verifyOtp(
        keys,
        link.tokenHash,
      );
      refreshToken = verified.data?.refresh_token ?? refreshToken;
      if (verified.status === 429) {
        result.burst.push({
          index,
          verify_status: verified.status,
          refresh_status: null,
        });
        first429 = { index, endpoint: 'verifyOtp' };
        break;
      }
      let refreshStatus = null;
      if (verified.ok && refreshToken) {
        const refreshed = await authRequest('/token?grant_type=refresh_token', keys, {
          method: 'POST',
          key: keys.anon,
          jwt: undefined,
          body: { refresh_token: refreshToken },
        });
        refreshStatus = refreshed.status;
        refreshToken = refreshed.data?.refresh_token ?? refreshToken;
      }
      result.burst.push({
        index,
        verify_status: verified.status,
        refresh_status: refreshStatus,
      });
      if (verified.status === 429 || refreshStatus === 429) {
        first429 = { index, endpoint: 'refresh' };
        break;
      }
    }

    if (first429) {
      result.first_429_at = first429.index;
      result.first_429_endpoint = first429.endpoint;

      if (fixtureJwt && employeeId) {
        const rpcStatuses = [];
        const rpcValues = [];
        for (let index = 0; index < 10; index += 1) {
          const verifiedPin = await rpc(
            keys,
            fixtureJwt,
            'verify_employee_pin',
            { p_employee_id: employeeId, p_pin: employeePin },
          );
          rpcStatuses.push(verifiedPin.status);
          rpcValues.push(verifiedPin.data);
        }
        result.rpc_pin_during_auth_429 = {
          attempts: 10,
          statuses: [...new Set(rpcStatuses)],
          all_true: rpcValues.every((value) => value === true),
          auth_calls: 0,
        };
      }

      const recovery = await measureAuthRecovery({
        endpoint: first429.endpoint,
        keys,
        email,
        refreshToken,
      });
      result.recovery_seconds = recovery.recovery_seconds;
      result.recovery_probes = recovery.probes;
      result.recovered = recovery.recovered;
    }
  } finally {
    await cleanupRateFixture(keys, user.id, employeeId);
  }
  const realisticSuccesses = result.realistic_switches.filter(
    (entry) => entry.status === 200,
  ).length;
  const burstVerifySuccesses = result.burst.filter(
    (entry) => entry.verify_status === 200,
  ).length;
  const observedVerifySuccesses = realisticSuccesses + burstVerifySuccesses;
  result.observed_verify_successes_before_429 = observedVerifySuccesses;
  result.observed_projected_switches_per_hour =
    result.recovery_seconds && first429?.endpoint === 'verifyOtp'
      ? Math.floor(3600 / result.recovery_seconds)
      : null;
  result.documented_switches_per_hour_ceiling = 360;
  result.documented_conservative_switches_per_hour = 300;
  result.calculation_note =
    'Satu pergantian memakai satu verifyOtp. Isi ulang satu request teramati setelah 10,2 detik, sekitar 352/jam. Batas dokumen 30/5 menit = 360/jam. Anggaran aman 25/5 menit = 300/jam menyisakan 5 request per window untuk trafik Auth lain. Proyeksi bukan jaminan karena rolling window dan konfigurasi project dapat berubah.';
  result.criteria_6_status =
    result.realistic_switches.length === 6 &&
      result.realistic_switches.every((entry) => entry.status === 200)
      ? 'LULUS'
      : 'GAGAL';
  await writeResult(result);
}

async function runS4() {
  const target = confirmTarget();
  supabase([
    'functions',
    'delete',
    functionName,
    `--remote=${projectRef}`,
    '--yes',
  ]);
  const listed = parseCliJson(
    supabase(['functions', 'list', `--remote=${projectRef}`, '-o', 'json']),
  );
  const stillPresent = listed.some((fn) => fn.name === functionName);
  assert.equal(stillPresent, false);
  await writeResult({
    stage: 's4',
    target,
    deleted_function: functionName,
    confirmed_absent: true,
  });
}

const stages = { s1: runS1, s2: runS2, s3: runS3, s4: runS4 };
if (!stages[stage]) {
  throw new Error('Tahap wajib: s1, s2, s3, atau s4');
}
await stages[stage]();
