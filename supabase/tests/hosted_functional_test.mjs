import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' }
  );
  const jsonMatch = stdout.match(/\[[\s\S]*\]/);
  if (!jsonMatch) throw new Error('Failed to parse api-keys JSON');
  const keys = JSON.parse(jsonMatch[0]);
  const anon = keys.find(k => k.name === 'anon' || k.tags === 'publishable')?.api_key;
  const service = keys.find(k => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  if (!anon || !service) throw new Error('Missing anon or service key');
  return { anon, service };
}

function runRemoteReadOnlySql(sql) {
  try {
    const stdout = execFileSync(
      supabaseExe,
      ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
      { cwd: 'D:\\Etoong', encoding: 'utf8' }
    );
    const jsonMatch = stdout.match(/\{[\s\S]*\}/);
    if (jsonMatch) {
      const parsed = JSON.parse(jsonMatch[0]);
      return parsed.rows || parsed;
    }
    return JSON.parse(stdout);
  } catch (err) {
    if (err.stdout) {
      const jsonMatch = err.stdout.match(/\{[\s\S]*\}/);
      if (jsonMatch) {
        const parsed = JSON.parse(jsonMatch[0]);
        return parsed.rows || parsed;
      }
    }
    throw err;
  }
}

async function apiRequest(path, { method = 'GET', headers = {}, body = null, token = null } = {}, anonKey) {
  const reqHeaders = {
    apikey: anonKey,
    ...headers,
  };
  if (token) {
    reqHeaders['Authorization'] = `Bearer ${token}`;
  }
  if (body && typeof body === 'object') {
    reqHeaders['Content-Type'] = 'application/json';
  }
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: reqHeaders,
    body: body ? (typeof body === 'string' ? body : JSON.stringify(body)) : undefined,
  });
  let data = null;
  const text = await res.text();
  try {
    data = JSON.parse(text);
  } catch {
    data = text;
  }
  return { status: res.status, ok: res.ok, data };
}

async function adminRequest(path, { method = 'GET', headers = {}, body = null } = {}, serviceKey) {
  const reqHeaders = {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    ...headers,
  };
  if (body && typeof body === 'object') {
    reqHeaders['Content-Type'] = 'application/json';
  }
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: reqHeaders,
    body: body ? (typeof body === 'string' ? body : JSON.stringify(body)) : undefined,
  });
  let data = null;
  const text = await res.text();
  try {
    data = JSON.parse(text);
  } catch {
    data = text;
  }
  return { status: res.status, ok: res.ok, data };
}

async function createAuthUser(serviceKey, email, password, fullName) {
  const res = await fetch(`${baseUrl}/auth/v1/admin/users`, {
    method: 'POST',
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    }),
  });
  const data = await res.json();
  if (!res.ok) {
    throw new Error(`Failed to create auth user ${email}: ${JSON.stringify(data)}`);
  }
  return data.id || data.user?.id;
}

async function signIn(email, password, anonKey) {
  const res = await fetch(`${baseUrl}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ email, password }),
  });
  const data = await res.json();
  if (!res.ok || !data.access_token) {
    throw new Error(`Failed to sign in ${email}: ${JSON.stringify(data)}`);
  }
  return data.access_token;
}

async function main() {
  console.log('===============================================================');
  console.log('ETOONG HOSTED FUNCTIONAL VERIFICATION (APPROVAL #4)');
  console.log('Target:', projectRef, '(', baseUrl, ')');
  console.log('===============================================================');

  const { anon, service } = getApiKeys();
  const runId = Date.now().toString(36);

  // 1. Invariant verification of existing database before running
  const preCheck = runRemoteReadOnlySql(`
    SELECT 
      (SELECT count(*) FROM public.transactions) as transactions,
      (SELECT count(*) FROM public.transaction_items) as items,
      (SELECT count(*) FROM public.stores) as stores,
      (SELECT count(*) FROM public.organizations) as orgs,
      (SELECT count(*) FROM public.organization_members) as members,
      (SELECT count(*) FROM public.products) as products,
      (SELECT count(*) FROM public.profiles) as profiles;
  `);
  console.log('Pre-test Database Invariants:', JSON.stringify(preCheck[0]));

  const emailOwnerA = `qa_owner_a_${runId}@etoong.test`;
  const emailCashierA = `qa_cashier_a_${runId}@etoong.test`;
  const emailOwnerB = `qa_owner_b_${runId}@etoong.test`;
  const emailCashierB = `qa_cashier_b_${runId}@etoong.test`;

  const passA = `PassA!${crypto.randomUUID().slice(0, 8)}`;
  const passCA = `PassCA!${crypto.randomUUID().slice(0, 8)}`;
  const passB = `PassB!${crypto.randomUUID().slice(0, 8)}`;
  const passCB = `PassCB!${crypto.randomUUID().slice(0, 8)}`;

  console.log(`\nCreating 4 dummy Auth accounts (runId: ${runId})...`);
  const ownerAId = await createAuthUser(service, emailOwnerA, passA, 'QA Owner Alpha');
  const cashierAId = await createAuthUser(service, emailCashierA, passCA, 'QA Cashier Alpha');
  const ownerBId = await createAuthUser(service, emailOwnerB, passB, 'QA Owner Beta');
  const cashierBId = await createAuthUser(service, emailCashierB, passCB, 'QA Cashier Beta');

  console.log('Auth accounts created:');
  console.log(`- Owner A:   ${ownerAId} (${emailOwnerA})`);
  console.log(`- Cashier A: ${cashierAId} (${emailCashierA})`);
  console.log(`- Owner B:   ${ownerBId} (${emailOwnerB})`);
  console.log(`- Cashier B: ${cashierBId} (${emailCashierB})`);

  // Setup Organizations, Stores, Members, and Products via admin PostgREST
  const productAId = crypto.randomUUID();
  const productBId = crypto.randomUUID();

  // Configure Org A and Store A
  await adminRequest(`/rest/v1/organizations?id=eq.${ownerAId}`, {
    method: 'PATCH',
    body: { name: 'QA Org Alpha (Approval #4)' },
  }, service);

  await adminRequest(`/rest/v1/stores?id=eq.${ownerAId}`, {
    method: 'PATCH',
    body: {
      name: 'QA Store Alpha Branch 1',
      onboarding_state: 'ready',
      inventory_enabled: true,
    },
  }, service);

  // Hook Cashier A to Store A
  await adminRequest(`/rest/v1/profiles?id=eq.${cashierAId}`, {
    method: 'PATCH',
    body: { store_id: ownerAId },
  }, service);

  await adminRequest('/rest/v1/store_members', {
    method: 'POST',
    headers: { Prefer: 'resolution=merge-duplicates' },
    body: {
      store_id: ownerAId,
      user_id: cashierAId,
      role: 'cashier',
      is_active: true,
    },
  }, service);

  // Configure Org B and Store B
  await adminRequest(`/rest/v1/organizations?id=eq.${ownerBId}`, {
    method: 'PATCH',
    body: { name: 'QA Org Beta (Approval #4)' },
  }, service);

  await adminRequest(`/rest/v1/stores?id=eq.${ownerBId}`, {
    method: 'PATCH',
    body: {
      name: 'QA Store Beta Branch 1',
      onboarding_state: 'ready',
      inventory_enabled: true,
    },
  }, service);

  // Hook Cashier B to Store B
  await adminRequest(`/rest/v1/profiles?id=eq.${cashierBId}`, {
    method: 'PATCH',
    body: { store_id: ownerBId },
  }, service);

  await adminRequest('/rest/v1/store_members', {
    method: 'POST',
    headers: { Prefer: 'resolution=merge-duplicates' },
    body: {
      store_id: ownerBId,
      user_id: cashierBId,
      role: 'cashier',
      is_active: true,
    },
  }, service);

  // Create Products
  await adminRequest('/rest/v1/products', {
    method: 'POST',
    body: [
      {
        id: productAId,
        name: 'Kopi Susu QA Alpha',
        category: 'Minuman',
        price: 20000,
        store_id: ownerAId,
        current_stock: 10,
        track_stock: true,
        created_by: ownerAId,
      },
      {
        id: productBId,
        name: 'Teh Tarik QA Beta',
        category: 'Minuman',
        price: 15000,
        store_id: ownerBId,
        current_stock: 10,
        track_stock: true,
        created_by: ownerBId,
      },
    ],
  }, service);

  const manifest = {
    runId,
    orgAId: ownerAId,
    storeAId: ownerAId,
    ownerAId,
    cashierAId,
    productAId,
    orgBId: ownerBId,
    storeBId: ownerBId,
    ownerBId,
    cashierBId,
    productBId,
  };
  console.log('\nFIXTURE MANIFEST:');
  console.log(JSON.stringify(manifest, null, 2));

  // Acquire authentic JWTs using password grant
  console.log('\nAuthenticating 4 accounts via GoTrue password grant...');
  const jwtOwnerA = await signIn(emailOwnerA, passA, anon);
  const jwtCashierA = await signIn(emailCashierA, passCA, anon);
  const jwtOwnerB = await signIn(emailOwnerB, passB, anon);
  const jwtCashierB = await signIn(emailCashierB, passCB, anon);
  console.log('All 4 JWT tokens acquired successfully.');

  const results = [];

  // =========================================================================
  // TEST 1: Direct DML on transactions Denied for Cashier A
  // =========================================================================
  console.log('\n--- TEST 1: Direct INSERT into transactions Denied ---');
  const t1 = await apiRequest('/rest/v1/transactions', {
    method: 'POST',
    token: jwtCashierA,
    headers: { Prefer: 'return=representation' },
    body: {
      invoice_number: `INV-QA-HACK-${runId}`,
      total_amount: 20000,
      payment_method: 'Cash',
      cashier_id: cashierAId,
      store_id: ownerAId,
    },
  }, anon);
  console.log('Response status:', t1.status, JSON.stringify(t1.data));
  const t1Pass = t1.status === 403 || t1.status === 401 || (t1.data?.code === '42501' || t1.data?.message?.includes('permission denied'));
  results.push({
    test: '1. Direct INSERT into transactions denied for Cashier A',
    expected: 'HTTP 401/403 or code 42501 permission denied',
    actual: `Status ${t1.status}, code ${t1.data?.code || 'N/A'}: ${t1.data?.message || JSON.stringify(t1.data)}`,
    pass: t1Pass,
  });

  // =========================================================================
  // TEST 2: Direct DML on transaction_items Denied for Cashier A
  // =========================================================================
  console.log('\n--- TEST 2: Direct INSERT into transaction_items Denied ---');
  const t2 = await apiRequest('/rest/v1/transaction_items', {
    method: 'POST',
    token: jwtCashierA,
    headers: { Prefer: 'return=representation' },
    body: {
      transaction_id: '71f28068-0045-46aa-907a-5ed8800639d3',
      product_id: productAId,
      product_name: 'Hack Item',
      product_price: 20000,
      quantity: 1,
      subtotal: 20000,
    },
  }, anon);
  console.log('Response status:', t2.status, JSON.stringify(t2.data));
  const t2Pass = t2.status === 403 || t2.status === 401 || (t2.data?.code === '42501' || t2.data?.message?.includes('permission denied'));
  results.push({
    test: '2. Direct INSERT into transaction_items denied for Cashier A',
    expected: 'HTTP 401/403 or code 42501 permission denied',
    actual: `Status ${t2.status}, code ${t2.data?.code || 'N/A'}: ${t2.data?.message || JSON.stringify(t2.data)}`,
    pass: t2Pass,
  });

  // =========================================================================
  // TEST 3: Cashier A Opens Shift via RPC
  // =========================================================================
  console.log('\n--- TEST 3: Open Cash Shift via RPC ---');
  const t3 = await apiRequest('/rest/v1/rpc/open_cash_shift', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_opening_cash: 50000,
      p_notes: `Shift QA Alpha ${runId}`,
      p_idempotency_key: `shift-idemp-qa-alpha-${runId}`,
    },
  }, anon);
  console.log('Response status:', t3.status, JSON.stringify(t3.data));
  const shiftAId = t3.data?.id;
  const t3Pass = t3.ok && t3.data?.status === 'open' && t3.data?.opening_cash === 50000;
  results.push({
    test: '3. Open Cash Shift via RPC open_cash_shift',
    expected: 'Status 200, shift status: open, opening_cash: 50000',
    actual: `Status ${t3.status}, shift_id: ${shiftAId}, status: ${t3.data?.status}`,
    pass: t3Pass,
  });

  // =========================================================================
  // TEST 4: Cashier A Creates Transaction via RPC
  // =========================================================================
  console.log('\n--- TEST 4: Create Transaction via RPC ---');
  const txIdempKey = `tx-qa-idemp-${runId}`;
  const invoiceNum = `INV-QA-A-${runId}`;
  const t4 = await apiRequest('/rest/v1/rpc/create_transaction_with_items', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_invoice_number: invoiceNum,
      p_total_amount: 40000,
      p_payment_method: 'Cash',
      p_cashier_id: cashierAId,
      p_items: [{ product_id: productAId, quantity: 2 }],
      p_idempotency_key: txIdempKey,
    },
  }, anon);
  console.log('Response status:', t4.status, JSON.stringify(t4.data));
  const txAId = t4.data?.id;

  // Check product stock after sale via read-only SQL
  const stockCheck = runRemoteReadOnlySql(`
    SELECT current_stock FROM public.products WHERE id = '${productAId}';
  `);
  const ledgerCheck = runRemoteReadOnlySql(`
    SELECT movement_type, quantity_delta, balance_after 
    FROM public.stock_movements 
    WHERE product_id = '${productAId}' AND movement_type = 'sale';
  `);
  console.log('Stock after sale:', stockCheck[0]?.current_stock);
  console.log('Ledger events:', JSON.stringify(ledgerCheck));

  const t4Pass = t4.ok && t4.data?.status === 'completed' && stockCheck[0]?.current_stock === 8 && ledgerCheck.length === 1 && ledgerCheck[0]?.quantity_delta === -2;
  results.push({
    test: '4. Create Transaction with Items via RPC (Stock & Ledger)',
    expected: 'Transaction completed, stock reduced 10->8, 1 sale ledger entry (-2)',
    actual: `Status ${t4.status}, tx_id: ${txAId}, stock: ${stockCheck[0]?.current_stock}, ledger: ${JSON.stringify(ledgerCheck[0])}`,
    pass: t4Pass,
  });

  // =========================================================================
  // TEST 5: RPC Idempotency Replay
  // =========================================================================
  console.log('\n--- TEST 5: RPC Idempotency Replay ---');
  const t5 = await apiRequest('/rest/v1/rpc/create_transaction_with_items', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_invoice_number: invoiceNum,
      p_total_amount: 40000,
      p_payment_method: 'Cash',
      p_cashier_id: cashierAId,
      p_items: [{ product_id: productAId, quantity: 2 }],
      p_idempotency_key: txIdempKey,
    },
  }, anon);
  console.log('Replay response status:', t5.status, JSON.stringify(t5.data));
  const stockReplay = runRemoteReadOnlySql(`SELECT current_stock FROM public.products WHERE id = '${productAId}';`);
  const t5Pass = t5.ok && t5.data?.id === txAId && stockReplay[0]?.current_stock === 8;
  results.push({
    test: '5. RPC Idempotency Replay returns same transaction without double stock cut',
    expected: 'Same transaction ID returned, stock unchanged at 8',
    actual: `Status ${t5.status}, tx_id: ${t5.data?.id}, stock: ${stockReplay[0]?.current_stock}`,
    pass: t5Pass,
  });

  // =========================================================================
  // TEST 6: Multi-Tenant Isolation (Cashier A reading Store B)
  // =========================================================================
  console.log('\n--- TEST 6: Multi-Tenant Read Isolation ---');
  const t6A = await apiRequest(`/rest/v1/transactions?store_id=eq.${ownerBId}`, {
    token: jwtCashierA,
  }, anon);
  const t6B = await apiRequest(`/rest/v1/products?store_id=eq.${ownerBId}`, {
    token: jwtCashierA,
  }, anon);
  const t6C = await apiRequest(`/rest/v1/organizations?id=eq.${ownerBId}`, {
    token: jwtCashierA,
  }, anon);

  console.log('Cashier A querying Store B transactions:', t6A.data);
  console.log('Cashier A querying Store B products:', t6B.data);
  console.log('Cashier A querying Org B:', t6C.data);

  const t6Pass = Array.isArray(t6A.data) && t6A.data.length === 0 &&
                 Array.isArray(t6B.data) && t6B.data.length === 0 &&
                 Array.isArray(t6C.data) && t6C.data.length === 0;
  results.push({
    test: '6. Multi-Tenant RLS: Cashier A cannot read Store B / Org B data',
    expected: 'Empty arrays [] for transactions, products, organizations of tenant B',
    actual: `txs: ${t6A.data?.length ?? t6A.data}, prods: ${t6B.data?.length ?? t6B.data}, orgs: ${t6C.data?.length ?? t6C.data}`,
    pass: t6Pass,
  });

  // =========================================================================
  // TEST 7: Cross-Tenant Transaction Creation Denied
  // =========================================================================
  console.log('\n--- TEST 7: Cross-Tenant Transaction Creation Denied ---');
  const t7 = await apiRequest('/rest/v1/rpc/create_transaction_with_items', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_invoice_number: `INV-QA-CROSS-${runId}`,
      p_total_amount: 15000,
      p_payment_method: 'Cash',
      p_cashier_id: cashierAId,
      p_items: [{ product_id: productBId, quantity: 1 }],
      p_idempotency_key: `tx-cross-${runId}`,
    },
  }, anon);
  console.log('Cross-tenant sale response status:', t7.status, JSON.stringify(t7.data));
  const t7Pass = !t7.ok && (t7.status === 400 || t7.status === 403 || t7.status === 404);
  results.push({
    test: '7. Cross-Tenant write: Cashier A selling Product B rejected',
    expected: 'HTTP 400/403/404 error (product belongs to another store)',
    actual: `Status ${t7.status}, error: ${t7.data?.message || JSON.stringify(t7.data)}`,
    pass: t7Pass,
  });

  // =========================================================================
  // TEST 8: Helper Probing & Privilege Escalation Denial
  // =========================================================================
  console.log('\n--- TEST 8: Helper Probing & Privilege Escalation Denial ---');
  // 8A: Probe can_access_store for other store
  const t8A = await apiRequest('/rest/v1/rpc/can_access_store', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_store_id: ownerBId, p_user_id: cashierAId },
  }, anon);

  // 8B: Probe can_access_store for other user
  const t8B = await apiRequest('/rest/v1/rpc/can_access_store', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_store_id: ownerBId, p_user_id: cashierBId },
  }, anon);

  // 8C: Probe organization_role_of for other org/user
  const t8C = await apiRequest('/rest/v1/rpc/organization_role_of', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_organization_id: ownerBId, p_user_id: cashierBId },
  }, anon);

  // 8D: Privilege escalation: update_organization_profile
  const t8D = await apiRequest('/rest/v1/rpc/update_organization_profile', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_organization_id: ownerAId, p_name: 'Hacked Organization' },
  }, anon);

  // 8E: Privilege escalation: upsert_organization_member
  const t8E = await apiRequest('/rest/v1/rpc/upsert_organization_member', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_organization_id: ownerAId, p_email: 'hacker@test.com', p_role: 'admin' },
  }, anon);

  // 8F: Direct private helper call
  const t8F = await apiRequest('/rest/v1/rpc/private_can_access_store', {
    method: 'POST',
    token: jwtCashierA,
    body: { p_store_id: ownerAId, p_user_id: cashierAId },
  }, anon);

  console.log('8A can_access_store(store_b, cashier_a):', t8A.data);
  console.log('8B can_access_store(store_b, cashier_b):', t8B.data);
  console.log('8C organization_role_of(org_b, cashier_b):', t8C.data);
  console.log('8D update_organization_profile:', t8D.status, t8D.data?.message);
  console.log('8E upsert_organization_member:', t8E.status, t8E.data?.message);
  console.log('8F private_can_access_store:', t8F.status, t8F.data?.message);

  const t8Pass = t8A.data === false &&
                 t8B.data === false &&
                 t8C.data === null &&
                 !t8D.ok && (t8D.data?.code === '42501' || t8D.data?.message?.includes('Akses organisasi ditolak')) &&
                 !t8E.ok && (t8E.data?.code === '42501' || t8E.data?.message?.includes('Hanya owner')) &&
                 (!t8F.ok || t8F.status === 404 || t8F.data?.code === '42501');
  results.push({
    test: '8. Helper Probing & Privilege Escalation Denial',
    expected: 'Probing returns false/null, org write RPCs rejected with 42501, private helper rejected',
    actual: `8A: ${t8A.data}, 8B: ${t8B.data}, 8C: ${t8C.data}, 8D: ${t8D.data?.code || t8D.status}, 8E: ${t8E.data?.code || t8E.status}, 8F: ${t8F.status}`,
    pass: t8Pass,
  });

  // =========================================================================
  // TEST 9: Saved Order Sync Basic Flow
  // =========================================================================
  console.log('\n--- TEST 9: Saved Order Sync Basic Flow ---');
  const opId = `sync-op-qa-${runId}`;
  const localId = `local-qa-${runId}`;
  const payload1 = {
    local_id: localId,
    server_id: null,
    table_name: 'Meja QA 1',
    items: [{ product_id: productAId, name: 'Kopi Susu QA Alpha', price: 20000, quantity: 1 }],
    total_amount: 20000,
    expected_version: null,
  };

  // 9A: Create
  const t9A = await apiRequest('/rest/v1/rpc/sync_saved_order_operation', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_operation_id: opId,
      p_operation_type: 'saved_order.upsert',
      p_payload: payload1,
      p_payload_hash: 'sha256:qa-01',
      p_occurred_at: '2026-11-08T12:00:00.000Z',
      p_client_schema_version: 1,
      p_device_id: 'qa-device-1',
      p_dependency_ids: [],
    },
  }, anon);
  console.log('9A sync create receipt:', t9A.status, JSON.stringify(t9A.data));
  const serverSavedOrderId = t9A.data?.aggregate_id;

  // 9B: Replay identical operation
  const t9B = await apiRequest('/rest/v1/rpc/sync_saved_order_operation', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_operation_id: opId,
      p_operation_type: 'saved_order.upsert',
      p_payload: payload1,
      p_payload_hash: 'sha256:qa-01',
      p_occurred_at: '2026-11-08T12:00:00.000Z',
      p_client_schema_version: 1,
      p_device_id: 'qa-device-1',
      p_dependency_ids: [],
    },
  }, anon);
  console.log('9B sync replay receipt:', t9B.status, JSON.stringify(t9B.data));

  // 9C: Version conflict update
  const t9C = await apiRequest('/rest/v1/rpc/sync_saved_order_operation', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_operation_id: `${opId}-conflict`,
      p_operation_type: 'saved_order.upsert',
      p_payload: { ...payload1, server_id: serverSavedOrderId, expected_version: 0 },
      p_payload_hash: 'sha256:qa-02',
      p_occurred_at: '2026-11-08T12:05:00.000Z',
      p_client_schema_version: 1,
      p_device_id: 'qa-device-1',
      p_dependency_ids: [],
    },
  }, anon);
  console.log('9C sync conflict receipt:', t9C.status, JSON.stringify(t9C.data));

  // 9D: Delete (Tombstone)
  const t9D = await apiRequest('/rest/v1/rpc/sync_saved_order_operation', {
    method: 'POST',
    token: jwtCashierA,
    body: {
      p_operation_id: `${opId}-del`,
      p_operation_type: 'saved_order.delete',
      p_payload: { server_id: serverSavedOrderId, local_id: localId, expected_version: 1 },
      p_payload_hash: 'sha256:qa-del',
      p_occurred_at: '2026-11-08T12:10:00.000Z',
      p_client_schema_version: 1,
      p_device_id: 'qa-device-1',
      p_dependency_ids: [],
    },
  }, anon);
  console.log('9D sync delete receipt:', t9D.status, JSON.stringify(t9D.data));

  // 9E: Cross-tenant isolation check on saved orders
  const t9E = await apiRequest(`/rest/v1/saved_orders?store_id=eq.${ownerAId}`, {
    token: jwtCashierB,
  }, anon);
  console.log('9E Cashier B querying Store A saved_orders:', t9E.data);

  const t9Pass = t9A.ok && t9A.data?.outcome === 'acknowledged' && t9A.data?.aggregate_version === 1 &&
                 t9B.ok && t9B.data?.outcome === 'acknowledged' && t9B.data?.aggregate_id === serverSavedOrderId &&
                 t9C.ok && t9C.data?.outcome === 'conflict' &&
                 t9D.ok && t9D.data?.outcome === 'acknowledged' &&
                 Array.isArray(t9E.data) && t9E.data.length === 0;
  results.push({
    test: '9. Saved Order Sync: Create, Replay, Conflict, Tombstone & Isolation',
    expected: 'Create: ack (v1), Replay: same receipt, Conflict: conflict, Delete: ack, Tenant B query: []',
    actual: `9A: ${t9A.data?.outcome} (v${t9A.data?.aggregate_version}), 9B: ${t9B.data?.outcome}, 9C: ${t9C.data?.outcome}, 9D: ${t9D.data?.outcome}, 9E: ${t9E.data?.length ?? t9E.data}`,
    pass: t9Pass,
  });

  // =========================================================================
  // TEST 10: Invariant Check on Original Business Data
  // =========================================================================
  console.log('\n--- TEST 10: Original Business Invariants Check ---');
  const dummyIdsList = `'${ownerAId}', '${cashierAId}', '${ownerBId}', '${cashierBId}'`;
  const postCheck = runRemoteReadOnlySql(`
    SELECT 
      (SELECT count(*) FROM public.transactions WHERE invoice_number NOT LIKE 'INV-QA-%') as original_transactions,
      (SELECT count(*) FROM public.transaction_items WHERE product_name NOT LIKE '%QA %') as original_items,
      (SELECT count(*) FROM public.stores WHERE id NOT IN (${dummyIdsList})) as original_stores,
      (SELECT count(*) FROM public.organizations WHERE id NOT IN (${dummyIdsList})) as original_orgs,
      (SELECT count(*) FROM public.organization_members WHERE organization_id NOT IN (${dummyIdsList})) as original_members,
      (SELECT count(*) FROM public.products WHERE name NOT LIKE '%QA %') as original_products,
      (SELECT count(*) FROM public.profiles WHERE id NOT IN (${dummyIdsList})) as original_profiles;
  `);
  console.log('Post-test Original Data Counts:', JSON.stringify(postCheck[0]));

  const origOk = postCheck[0]?.original_transactions === 2 &&
                 postCheck[0]?.original_items === 7 &&
                 postCheck[0]?.original_stores === 4 &&
                 postCheck[0]?.original_orgs === 4 &&
                 postCheck[0]?.original_members === 4 &&
                 postCheck[0]?.original_products === 7 &&
                 postCheck[0]?.original_profiles === 4;

  results.push({
    test: '10. Original Business Data Invariants Unmodified',
    expected: '2 tx, 7 items, 4 stores, 4 orgs, 4 members, 7 products, 4 profiles completely untouched',
    actual: JSON.stringify(postCheck[0]),
    pass: origOk,
  });

  console.log('\n===============================================================');
  console.log('SUMMARY RESULTS:');
  console.log('===============================================================');
  let allPass = true;
  for (const r of results) {
    console.log(`[${r.pass ? 'PASS' : 'FAIL'}] ${r.test}`);
    console.log(`       Expected: ${r.expected}`);
    console.log(`       Actual:   ${r.actual}`);
    if (!r.pass) allPass = false;
  }
  console.log('===============================================================');
  console.log('OVERALL FUNCTIONAL STATUS:', allPass ? 'ALL TESTS PASSED' : 'SOME TESTS FAILED');
  console.log('===============================================================');

  const reportData = {
    allPass,
    manifest,
    results,
    preCheck: preCheck[0],
    postCheck: postCheck[0],
    timestamp: new Date().toISOString(),
  };
  return reportData;
}

main().then(data => {
  process.stdout.write(`\n__TEST_JSON_RESULT__:${JSON.stringify(data)}:__END_TEST_JSON_RESULT__\n`);
}).catch(err => {
  console.error('Test execution failed:', err);
  process.exit(1);
});
