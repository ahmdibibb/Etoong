// Smoke tulis hosted PK-05 pada Etoong Dev. Jangan jalankan tanpa approval PO:
//   APPROVE_SMOKE_TULIS=1 node hosted_pk05_smoke_test.mjs
// Semua fixture dibuat baru dan dihapus di finally. Tidak menyentuh data lain.
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('DITOLAK: set APPROVE_SMOKE_TULIS=1 setelah approval tertulis PO.');
  process.exit(2);
}

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const keys = JSON.parse(stdout.match(/\[[\s\S]*\]/)[0]);
  const anon = keys.find((k) => k.name === 'anon' || k.tags === 'publishable')?.api_key;
  const service = keys.find((k) => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  if (!anon || !service) throw new Error('anon/service key tidak ditemukan');
  return { anon, service };
}

async function request(path, { method = 'GET', jwt, key, body } = {}) {
  const headers = { apikey: key };
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  return { status: res.status, ok: res.ok, data };
}

const rpc = (jwt, anon, fn, body) =>
  request(`/rest/v1/rpc/${fn}`, { method: 'POST', jwt, key: anon, body });

function sqlRows(sql) {
  const stdout = execFileSync(
    supabaseExe,
    ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const json = stdout.match(/\{[\s\S]*\}/);
  if (!json) throw new Error('Gagal membaca hasil SQL read-only');
  return JSON.parse(json[0]).rows;
}

const brief = (r) => `status=${r.status} code=${r.data?.code ?? '-'}`;
const makeUser = (service, email, password, fullName, confirm = true) =>
  request('/auth/v1/admin/users', {
    method: 'POST', key: service, jwt: service,
    body: {
      email, password, email_confirm: confirm,
      user_metadata: { full_name: fullName },
    },
  });
const signIn = (anon, email, password) =>
  request('/auth/v1/token?grant_type=password', {
    method: 'POST', key: anon, body: { email, password },
  });
const admin = (service, path, options = {}) =>
  request(path, { ...options, key: service, jwt: service });
const quiet = async (service, path, options) => {
  try { await admin(service, path, options); } catch { /* best effort */ }
};

async function expectErr(name, fn, code) {
  const r = await fn();
  assert.equal(r.ok, false, `${name} harus ditolak, dapat ${brief(r)}`);
  if (code) assert.equal(r.data?.code, code, `${name}: ${brief(r)}`);
  return r;
}

const results = [];
async function check(name, fn) {
  try {
    const detail = await fn();
    results.push({ name, ok: true, detail });
    console.log(`PASS  ${name}${detail ? ` — ${detail}` : ''}`);
  } catch (error) {
    results.push({ name, ok: false, error });
    console.log(`FAIL  ${name}: ${String(error?.message ?? error)}`);
  }
}

async function main() {
  const { anon, service } = getApiKeys();
  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  const ownerEmail = `qa_pk05_owner_${runId}@etoong.test`;
  const memberEmail = `qa_pk05_member_${runId}@etoong.test`;
  const owner2Email = `qa_pk05_owner2_${runId}@etoong.test`;
  const staleEmail = `qa_pk05_stale_${runId}@etoong.test`;
  const uids = [];
  const storeIds = [];

  console.log(`Target ${projectRef} runId ${runId}`);

  try {
    // ── signUp (Auth Admin createUser + email_confirm) memicu bootstrap ──
    let ownerId;
    let ownerJwt;
    await check('signUp membuat bootstrap store/profile (needs_business_type)', async () => {
      const r = await makeUser(service, ownerEmail, password, 'Budi Santoso');
      assert.equal(r.ok, true, `createUser: ${brief(r)}`);
      ownerId = r.data.id ?? r.data.user?.id;
      uids.push(ownerId); storeIds.push(ownerId);
      const rows = sqlRows(`select onboarding_state from public.stores where id='${ownerId}';`);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].onboarding_state, 'needs_business_type');
      const pr = sqlRows(`select id from public.profiles where id='${ownerId}';`);
      assert.equal(pr.length, 1);
      return `store=${ownerId}`;
    });

    await check('signIn menghasilkan JWT', async () => {
      const r = await signIn(anon, ownerEmail, password);
      assert.equal(r.ok, true, brief(r));
      ownerJwt = r.data.access_token;
      assert.ok(ownerJwt);
      return `claims uid=${JSON.parse(Buffer.from(ownerJwt.split('.')[1], 'base64url')).sub}`;
    });

    const save = (jwt, type = 'fnb_cafe', name = 'Kopi Senja') =>
      rpc(jwt, anon, 'save_business_info', {
        p_owner_name: 'Budi Santoso', p_business_name: name, p_business_type: type,
        p_province: null, p_city: null, p_address: null, p_phone: null,
      });

    await check('save_business_info (Kuliner) -> 3 kategori produk + 6 pengeluaran', async () => {
      const r = await save(ownerJwt);
      assert.equal(r.ok, true, brief(r));
      const pc = sqlRows(`select count(*)::int AS n from public.product_categories where organization_id='${ownerId}';`);
      const ec = sqlRows(`select count(*)::int AS n from public.expense_categories where store_id='${ownerId}';`);
      const st = sqlRows(`select business_type, onboarding_state from public.stores where id='${ownerId}';`);
      assert.equal(pc[0].n, 3, `product_categories=${pc[0].n}`);
      assert.equal(ec[0].n, 6, `expense_categories=${ec[0].n}`);
      assert.equal(st[0].business_type, 'fnb_cafe');
      return `product=${pc[0].n} expense=${ec[0].n} state=${st[0].onboarding_state}`;
    });

    await check('save_business_info kedua sebelum ready menambah 0', async () => {
      const r = await save(ownerJwt);
      assert.equal(r.ok, true, brief(r));
      const pc = sqlRows(`select count(*)::int AS n from public.product_categories where organization_id='${ownerId}';`);
      const ec = sqlRows(`select count(*)::int AS n from public.expense_categories where store_id='${ownerId}';`);
      assert.equal(pc[0].n, 3);
      assert.equal(ec[0].n, 6);
      return `product=${pc[0].n} expense=${ec[0].n}`;
    });

    await check('apply_business_template dua kali idempoten', async () => {
      const a = await rpc(ownerJwt, anon, 'apply_business_template', { p_store_id: ownerId });
      const b = await rpc(ownerJwt, anon, 'apply_business_template', { p_store_id: ownerId });
      assert.equal(a.ok, true, brief(a));
      assert.equal(b.ok, true, brief(b));
      const pc = sqlRows(`select count(*)::int AS n from public.product_categories where organization_id='${ownerId}';`);
      const ec = sqlRows(`select count(*)::int AS n from public.expense_categories where store_id='${ownerId}';`);
      assert.equal(pc[0].n, 3);
      assert.equal(ec[0].n, 6);
      return `product=${pc[0].n} expense=${ec[0].n}`;
    });

    await check('kode usaha tak dikenal ditolak 22023', async () => {
      const r = await expectErr('unknown type', () => save(ownerJwt, 'no_such_code'), '22023');
      return brief(r);
    });

    await check('save_initial_settings menyimpan pengaturan', async () => {
      const r = await rpc(ownerJwt, anon, 'save_initial_settings', {
        p_inventory_enabled: true, p_tax_enabled: false, p_tax_rate: 0,
      });
      assert.equal(r.ok, true, brief(r));
      const st = sqlRows(`select inventory_enabled, tax_enabled, tax_rate from public.stores where id='${ownerId}';`);
      assert.equal(st[0].inventory_enabled, true);
      assert.equal(st[0].tax_enabled, false);
      return `inventory=${st[0].inventory_enabled} tax=${st[0].tax_enabled}`;
    });

    await check('complete_business_onboarding -> ready', async () => {
      const r = await rpc(ownerJwt, anon, 'complete_business_onboarding', {});
      assert.equal(r.ok, true, brief(r));
      const st = sqlRows(`select onboarding_state, onboarding_completed_at from public.stores where id='${ownerId}';`);
      assert.equal(st[0].onboarding_state, 'ready');
      assert.ok(st[0].onboarding_completed_at);
      return `state=${st[0].onboarding_state}`;
    });

    await check('save_business_info setelah ready ditolak 23514', async () => {
      const r = await expectErr('after ready info', () => save(ownerJwt), '23514');
      const st = sqlRows(`select business_type from public.stores where id='${ownerId}';`);
      assert.equal(st[0].business_type, 'fnb_cafe');
      return brief(r);
    });

    await check('save_initial_settings setelah ready ditolak 23514', async () => {
      const r = await expectErr('after ready settings',
        () => rpc(ownerJwt, anon, 'save_initial_settings', {
          p_inventory_enabled: false, p_tax_enabled: true, p_tax_rate: 10,
        }), '23514');
      return brief(r);
    });

    await check('anon ditolak', async () => {
      const r = await expectErr('anon', () => save(null));
      return brief(r);
    });

    await check('non-Owner ditolak 42501', async () => {
      const m = await makeUser(service, memberEmail, password, 'Kasir Uji');
      assert.equal(m.ok, true, brief(m));
      const mid = m.data.id ?? m.data.user?.id;
      uids.push(mid); storeIds.push(mid);
      const mr = await signIn(anon, memberEmail, password);
      assert.equal(mr.ok, true, brief(mr));
      const patched = await admin(service, `/rest/v1/profiles?id=eq.${mid}`, {
        method: 'PATCH', body: { store_id: ownerId },
      });
      assert.equal(patched.ok, true, brief(patched));
      const sm = await admin(service, '/rest/v1/store_members', {
        method: 'POST', body: { store_id: ownerId, user_id: mid, role: 'cashier', is_active: true },
      });
      assert.equal(sm.ok, true, brief(sm));
      const r = await expectErr('non-owner',
        () => save(mr.data.access_token, 'fnb_cafe', 'Toki'), '42501');
      return brief(r);
    });

    await check('konkurensi dua save_business_info paralel (owner2)', async () => {
      const o = await makeUser(service, owner2Email, password, 'Pemilik Dua');
      assert.equal(o.ok, true, brief(o));
      const oid = o.data.id ?? o.data.user?.id;
      uids.push(oid); storeIds.push(oid);
      const sr = await signIn(anon, owner2Email, password);
      assert.equal(sr.ok, true, brief(sr));
      const [a, b] = await Promise.all([
        save(sr.data.access_token, 'retail_grocery', 'Toko Satu'),
        save(sr.data.access_token, 'retail_grocery', 'Toko Dua'),
      ]);
      const pc = sqlRows(`select count(*)::int AS n from public.product_categories where organization_id='${oid}';`);
      const ec = sqlRows(`select count(*)::int AS n from public.expense_categories where store_id='${oid}';`);
      assert.equal(pc[0].n, 1, `product=${pc[0].n}`); // Retail: 1 kategori produk
      assert.equal(ec[0].n, 5, `expense=${ec[0].n}`); // Retail: 5 kategori pengeluaran
      return `a=${brief(a)} b=${brief(b)} product=${pc[0].n} expense=${ec[0].n}`;
    });

    // ── list_stale_unverified_accounts ──
    let staleId;
    await check('fixture akun tak terverifikasi dibuat', async () => {
      const r = await makeUser(service, staleEmail, password, 'Stale', false);
      assert.equal(r.ok, true, brief(r));
      staleId = r.data.id ?? r.data.user?.id;
      uids.push(staleId); storeIds.push(staleId);
      return `user=${staleId}`;
    });

    await check('list_stale_unverified_accounts: anon ditolak', async () => {
      const r = await expectErr('anon stale list',
        () => rpc(null, anon, 'list_stale_unverified_accounts', { p_min_age_days: 1 }));
      return brief(r);
    });

    await check('list_stale_unverified_accounts: authenticated ditolak 42501', async () => {
      const r = await expectErr('auth stale list',
        () => rpc(ownerJwt, anon, 'list_stale_unverified_accounts', { p_min_age_days: 1 }), '42501');
      return brief(r);
    });

    await check('list_stale_unverified_accounts: service_role OK, kering, tanpa DELETE', async () => {
      const before = (await admin(service, '/auth/v1/admin/users?per_page=1000')).data?.users?.length ?? -1;
      const r = await admin(service, '/rest/v1/rpc/list_stale_unverified_accounts', {
        method: 'POST', body: { p_min_age_days: 0 },
      });
      assert.equal(r.ok, true, brief(r));
      const after = (await admin(service, '/auth/v1/admin/users?per_page=1000')).data?.users?.length ?? -1;
      assert.equal(after, before, `jumlah auth.users berubah ${before} -> ${after}`);
      const still = await admin(service, `/auth/v1/admin/users/${staleId}`);
      assert.equal(still.ok, true, `fixture stale ikut terhapus: ${brief(still)}`);
      const def = sqlRows(`select pg_get_functiondef('public.list_stale_unverified_accounts(integer)'::regprocedure) as def;`)[0].def;
      assert.equal(/\bDELETE\b/i.test(def), false, 'definisi fungsi mengandung DELETE');
      return `rows=${Array.isArray(r.data) ? r.data.length : '-'} users=${before}->${after}`;
    });
  } finally {
    console.log('Cleanup fixture PK-05...');
    for (const sid of storeIds) {
      await quiet(service, `/rest/v1/registers?store_id=eq.${sid}`, { method: 'DELETE' });
      await quiet(service, `/rest/v1/expense_categories?store_id=eq.${sid}`, { method: 'DELETE' });
    }
    for (const oid of [...uids, ...storeIds]) {
      await quiet(service, `/rest/v1/product_categories?organization_id=eq.${oid}`, { method: 'DELETE' });
      await quiet(service, `/rest/v1/organization_members?organization_id=eq.${oid}`, { method: 'DELETE' });
    }
    for (const uid of uids) {
      await quiet(service, `/rest/v1/profiles?id=eq.${uid}`, {
        method: 'PATCH', body: { store_id: null },
      });
    }
    for (const sid of storeIds) {
      await quiet(service, `/rest/v1/stores?id=eq.${sid}`, { method: 'DELETE' });
    }
    for (const oid of [...uids, ...storeIds]) {
      await quiet(service, `/rest/v1/organizations?id=eq.${oid}`, { method: 'DELETE' });
    }
    for (const uid of uids) {
      await quiet(service, `/rest/v1/profiles?id=eq.${uid}`, { method: 'DELETE' });
      await quiet(service, `/auth/v1/admin/users/${uid}`, { method: 'DELETE' });
    }
    console.log('Cleanup selesai.');
  }

  await check('cleanup: sisa fixture 0 baris', async () => {
    const idList = [...new Set([...uids, ...storeIds])];
    const q = (t, col) =>
      sqlRows(`select count(*)::int AS n from public.${t} where ${col} in (${idList.map((x) => `'${x}'`).join(',')});`)[0].n;
    const authCount = (await admin(service, '/auth/v1/admin/users?per_page=1000')).data?.users ?? [];
    const authLeft = authCount.filter((u) => [ownerEmail, memberEmail, owner2Email, staleEmail].includes(u.email));
    const detail = [
      `auth.users=${authLeft.length}`,
      `stores=${q('stores', 'id')}`,
      `profiles=${q('profiles', 'id')}`,
      `organizations=${q('organizations', 'id')}`,
      `product_categories=${q('product_categories', 'organization_id')}`,
      `expense_categories=${q('expense_categories', 'store_id')}`,
      `store_members=${q('store_members', 'store_id')}`,
      `registers=${q('registers', 'store_id')}`,
    ].join(' ');
    assert.equal(authLeft.length, 0);
    for (const t of ['stores', 'profiles', 'organizations']) assert.equal(q(t, 'id'), 0, t);
    assert.equal(q('product_categories', 'organization_id'), 0);
    assert.equal(q('expense_categories', 'store_id'), 0);
    return detail;
  });

  const passed = results.filter((r) => r.ok).length;
  console.log(`\nHasil PK-05 smoke hosted: ${passed}/${results.length} lulus`);
  if (passed !== results.length) process.exit(1);
}

main().catch((err) => { console.error('Fatal error:', err); process.exit(1); });
