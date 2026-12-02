// Membangun ulang supabase/complete_fresh_setup.sql dari rantai migrasi resmi
// (Phase 1 + Phase 2 + Phase 3 + Phase 4 + Phase 5), lalu MEMBUKTIKAN hasilnya
// berjalan di database kosong dan memuat semua tabel/RPC yang dipakai
// aplikasi Flutter (lib/).
import { readFile, writeFile, readdir, stat } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

const root = new URL('../', import.meta.url);
const migDir = new URL('migrations/', root);
const PHASE3_ENFORCE = 'migrations/20261112000100_phase3_register_enforce.sql';

// Urutan terverifikasi. Beberapa file punya prasyarat tabel, jadi urutan
// README lama (add_tax sebelum kalkulasi) TIDAK bisa dipakai di DB kosong.
// Legacy SQL tidak lagi berada di migrations/ agar Supabase CLI tidak
// memperingatkan/mencoba menerapkannya ulang; file tetap menjadi sumber
// snapshot fresh melalui archive/legacy_sql/.
const LEGACY = 'archive/legacy_sql/';

const BASE = [
  'schema.sql',
  `${LEGACY}create_kalkulasi_tables.sql`,
  `${LEGACY}add_tax_store_expense_guards.sql`,
  `${LEGACY}add_transfer_payment_method.sql`,
  `${LEGACY}fix_missing_subtotal_tax_columns.sql`,
  `${LEGACY}phase3_discount_tax_exempt_void.sql`,
  `${LEGACY}fix_security_audit_final.sql`,
  `${LEGACY}harden_pricing_tax_void.sql`,
  `${LEGACY}harden_create_transaction_rpc.sql`,
  `${LEGACY}create_attendance_tables.sql`,
  `${LEGACY}secure_employee_pin.sql`,
  `${LEGACY}lock_expense_categories.sql`,
  `${LEGACY}prepare_stock_opname.sql`,
  `${LEGACY}fix_rpc_overload_and_stock_pricing.sql`,
  `${LEGACY}create_stock_opname_tables.sql`,
  'migrations/20261102000000_phase1_business_onboarding.sql',
  'migrations/20261102000100_phase1_require_legacy_business_profile.sql',
];

const baseMigrationNames = new Set([
  '20261102000000_phase1_business_onboarding.sql',
  '20261102000100_phase1_require_legacy_business_profile.sql',
]);

// Urutkan migration berdasarkan timestamp agar nama phase tidak melompati dependency.
const forwardMigrations = (await readdir(migDir))
  .filter(
    (f) => /^\d{14}_[a-z0-9_]+\.sql$/.test(f) && !baseMigrationNames.has(f),
  )
  .sort()
  .map((f) => `migrations/${f}`);

const ORDER = [
  ...BASE,
  ...forwardMigrations,
];

// Perbaikan non-destruktif: pernyataan ini ambigu bila ada dua overload.
const REPAIRS = [
  {
    file: 'archive/legacy_sql/fix_security_audit_final.sql',
    from: 'COMMENT ON FUNCTION public.create_transaction_with_items IS',
    to: 'COMMENT ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) IS',
  },
];

let snapshot = `-- ============================================================
-- ETOONG / KOPRAS — FRESH INSTALL SNAPSHOT
--   (Phase 1 + Phase 2 + Phase 3 Foundation/Expand/Enforce + Phase 4 + Phase 5)
-- Dihasilkan & diverifikasi oleh supabase/tests/build_fresh_setup.mjs
-- Sumber kebenaran: supabase/migrations/ + supabase/archive/legacy_sql/ (urutan di bawah).
-- Stage 3 Enforce sudah menjadi migration aktif terakhir dan termasuk snapshot ini.
-- Jalankan SEKALI pada project Supabase baru di SQL Editor.
-- ============================================================
--
-- Urutan file sumber:
${ORDER.map((f, i) => `-- ${String(i + 1).padStart(2, '0')}. ${f}`).join('\n')}
--
-- ============================================================

`;

for (const rel of ORDER) {
  let sql = await readFile(new URL(rel, root), 'utf8');
  for (const r of REPAIRS) {
    if (r.file === rel) sql = sql.split(r.from).join(r.to);
  }
  snapshot += `\n-- ================= ${rel} =================\n\n${sql.trimEnd()}\n`;
}

snapshot = `${snapshot.trimEnd()}\n`;
await writeFile(new URL('complete_fresh_setup.sql', root), snapshot, 'utf8');
console.log(`Snapshot ditulis: supabase/complete_fresh_setup.sql (${ORDER.length} file sumber).`);

// ── Verifikasi 1: jalankan dari database kosong ──
const db = new PGlite();
await db.exec(`
  CREATE SCHEMA IF NOT EXISTS auth;
  CREATE SCHEMA IF NOT EXISTS extensions;
  DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
  END $$;
  CREATE TABLE IF NOT EXISTS auth.users (
    id UUID PRIMARY KEY, email TEXT, email_confirmed_at TIMESTAMPTZ,
    raw_user_meta_data JSONB DEFAULT '{}'::jsonb, raw_app_meta_data JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW());
  CREATE TABLE IF NOT EXISTS auth.sessions (id UUID PRIMARY KEY);
  CREATE OR REPLACE FUNCTION auth.uid() RETURNS UUID LANGUAGE sql STABLE
    AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::UUID';
  CREATE OR REPLACE FUNCTION extensions.crypt(text, text) RETURNS text LANGUAGE sql AS 'SELECT $1';
  CREATE OR REPLACE FUNCTION extensions.gen_salt(text) RETURNS text LANGUAGE sql AS 'SELECT ''shim''';
`);

// PGlite tidak membundel pgcrypto (Supabase menyediakannya di schema extensions).
const runnable = snapshot
  .split('CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;')
  .join('-- pgcrypto: disediakan Supabase (shim dipakai saat verifikasi)');

try {
  await db.exec(runnable);
  console.log('OK   snapshot berjalan pada database kosong');
} catch (error) {
  console.log('FAIL snapshot:', error.message);
  process.exit(1);
}

// ── Verifikasi 2: objek yang diharapkan ada ──
const expectTables = [
  'profiles','products','transactions','transaction_items','stores',
  'expense_categories','daily_expenses','employees','attendance_records',
  'stock_opname_sessions','stock_opname_items','store_members',
  'store_role_permissions','store_activity_log','stock_movements',
  'suppliers','purchase_invoices','purchase_invoice_items',
  'goods_receipts','goods_receipt_items','cash_shifts','cash_shift_movements',
  'rpc_idempotency','legacy_account_repair_issues','saved_orders',
  'saved_order_sync_operations','organizations','organization_members',
  'organization_backfill_issues','registers',
  'product_categories','employee_branch_assignments',
  'financial_ledger_entries','user_pins','pin_proofs',
  'business_group_templates','business_types',
  'business_template_product_categories','business_template_expense_categories',
  'registered_devices',
  'device_pairing_codes',
];
const expectFns = [
  'create_transaction_with_items','void_transaction','get_daily_summaries',
  'current_store_id','current_store_role','handle_new_user',
  'create_employee','employee_clock_in','employee_clock_out',
  'start_stock_opname_session','create_stock_opname_session','finalize_stock_opname',
  'record_opname_count','submit_opname_for_approval','approve_opname','reject_opname',
  'request_opname_recount','post_stock_opname','cancel_stock_opname_session',
  'apply_stock_movement','record_product_opening_stock','set_product_opening_stock',
  'save_purchase_invoice','cancel_purchase_invoice','post_goods_receipt',
  'reverse_goods_receipt','upsert_supplier','open_cash_shift','close_cash_shift',
  'record_cash_movement','get_active_cash_shift','get_cash_shift_summary',
  'upsert_store_member','deactivate_store_member','has_store_permission',
  'require_store_permission','complete_business_onboarding','get_business_onboarding',
  'save_business_profile','save_business_type','save_held_order',
  'delete_held_order','convert_held_order_to_sale','sync_saved_order_operation',
  'organization_role_of','can_access_store','ensure_store_organization',
  'list_authorized_branches','create_branch','switch_active_branch','copy_catalog',
  'update_organization_profile','update_branch_profile','set_branch_active',
  'upsert_organization_member','deactivate_organization_member',
  'list_authorized_registers','create_register','update_register','set_register_active',
  'open_cash_shift_v2','get_active_cash_shift_v2','list_open_shifts','list_activity_log','create_transaction_with_items_v2',
  'private_normalize_indonesian_phone',
  'convert_held_order_to_sale_v2','record_cash_movement_v2',
  'get_cash_shift_summary_v2','close_cash_shift_v2',
  'resolve_active_shift_v2','create_transaction_with_items_internal','enforce_phase3_transaction_context',
  'current_organization_id','employee_assigned_to_store',
  'assign_employee_branch','list_employee_branches',
  'get_financial_report','get_financial_day_summary',
  'get_shift_ledger_reconciliation','backfill_financial_ledger',
  'ledger_append_entry','ledger_record_sale','ledger_record_sale_void',
  'ledger_record_expense','ledger_record_cash_movement',
  'ledger_record_shift_open','ledger_record_shift_variance',
  'financial_scope_store_ids',
  'record_expense_v1','delete_expense_v1',
  'create_expense_category_v1','delete_expense_category_v1',
  'resolve_correction_shift','resolve_expense_shift',
  'cash_shift_summary_payload',
  'cash_shift_post_close_corrections','guard_closed_cash_shift',
  'guard_expense_fund_source','guard_expense_drawer_refund',
  'private_check_pin','private_consume_pin_proof','get_my_pin_status',
  'set_my_pin','change_my_pin','verify_my_pin','recover_my_pin',
  'reset_user_pin','set_employee_pin','ensure_owner_default_pin',
  'private_has_fresh_password_amr',
  'private_device_employees',
  'private_insert_registered_device','register_device','create_pairing_code',
  'list_pairing_codes','revoke_pairing_code','private_redeem_pairing_code',
  'private_sync_employee_branch_access','private_revoke_user_device_sessions',
  'private_employee_number_prefix','private_next_employee_number','private_assign_employee_number',
  'private_normalize_employee_profile','create_employee_account','update_employee_profile','list_team_members',
  'private_build_shift_close_report','close_cash_shift_v3',
  'preview_shift_close','get_shift_close_report','guard_shift_close_rpc',
  'void_transaction_v2','guard_product_price_permission',
  'guard_store_tax_permission','log_product_price_change',
  'list_business_types','save_business_info','save_initial_settings',
  'apply_business_template','get_store_setup_defaults',
  'list_stale_unverified_accounts','assert_business_owner',
  'canonical_business_type_code','legacy_business_type_code',
  'create_product_category_v1','rename_product_category_v1','set_product_category_active_v1',
  'list_product_categories_v1','delete_product_v1','pk08_guard_product_status','pk08_require_active_product',
  'get_business_overview',
  'private_log_device_login','private_log_attendance','log_cashier_exit',
  'list_cash_shift_reports','list_product_category_usage','list_organization_branches',
];

const tables = (await db.query(`SELECT tablename FROM pg_tables WHERE schemaname='public'`)).rows.map((r) => r.tablename);
const fns = (await db.query(`SELECT DISTINCT p.proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'`)).rows.map((r) => r.proname);

const missingT = expectTables.filter((t) => !tables.includes(t));
const missingF = expectFns.filter((f) => !fns.includes(f));
console.log(`Tabel publik: ${tables.length} | Fungsi publik: ${fns.length}`);
if (missingT.length) console.log(`TABEL HILANG: ${missingT.join(', ')}`);
if (missingF.length) console.log(`FUNGSI HILANG: ${missingF.join(', ')}`);

// ── Verifikasi 3: semua tabel & RPC yang dipanggil aplikasi Flutter ──
async function walk(dir) {
  const out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const full = new URL(`${entry.name}${entry.isDirectory() ? '/' : ''}`, dir);
    if (entry.isDirectory()) out.push(...(await walk(full)));
    else if (entry.name.endsWith('.dart')) out.push(full);
  }
  return out;
}

let dartFiles = [];
try {
  dartFiles = await walk(new URL('../../lib/', import.meta.url));
} catch {
  console.log('(folder lib/ tidak ditemukan; lewati cek aplikasi)');
}

const rpcUsed = new Set();
const tableConsts = new Set();
for (const file of dartFiles) {
  const src = await readFile(file, 'utf8');
  for (const m of src.matchAll(/rpc\(\s*'([a-z0-9_]+)'/g)) rpcUsed.add(m[1]);
  const block = src.match(/class SupaTables[\s\S]*?\n}/);
  if (block) {
    for (const m of block[0].matchAll(/static const String \w+ = '([a-z0-9_]+)';/g)) tableConsts.add(m[1]);
  }
}

const missingRpc = [...rpcUsed].filter((r) => !fns.includes(r));
const missingTable = [...tableConsts].filter((t) => !tables.includes(t));
console.log(`RPC dipakai lib/: ${rpcUsed.size} | konstanta tabel SupaTables: ${tableConsts.size}`);
if (missingRpc.length) console.log(`RPC DIPAKAI TAPI TIDAK ADA: ${missingRpc.join(', ')}`);
if (missingTable.length) console.log(`TABEL DIPAKAI TAPI TIDAK ADA: ${missingTable.join(', ')}`);

const savedOrdersSecurity = (
  await db.query(`
    SELECT c.relrowsecurity, c.relforcerowsecurity,
           EXISTS (
             SELECT 1 FROM pg_policies p
             WHERE p.schemaname = 'public'
               AND p.tablename = 'saved_orders'
               AND p.cmd = 'SELECT'
           ) AS has_select_policy
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'saved_orders';
  `)
).rows[0];
const savedOrdersRlsOk = Boolean(
  savedOrdersSecurity?.relrowsecurity &&
    savedOrdersSecurity?.relforcerowsecurity &&
    savedOrdersSecurity?.has_select_policy,
);
if (!savedOrdersRlsOk) {
  console.log('RLS SAVED ORDERS HILANG: ENABLE + FORCE + SELECT policy wajib ada');
}

const dataHardening = (
  await db.query(`
    SELECT
      (
        SELECT count(*) = 9
          AND bool_and(policyname LIKE 'PK03 %')
        FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename IN (
            'employees', 'stock_opname_sessions', 'stock_opname_items',
            'attendance_records', 'transactions', 'transaction_items',
            'cash_shifts', 'cash_shift_movements'
          )
      ) AS policies_ok,
      NOT has_column_privilege(
        'authenticated', 'public.employees', 'pin_hash', 'SELECT'
      ) AS pin_select_closed,
      NOT has_column_privilege(
        'authenticated', 'public.employees', 'pin_hash', 'UPDATE'
      ) AS pin_update_closed,
      has_column_privilege(
        'authenticated', 'public.employees', 'name', 'SELECT'
      ) AS employee_safe_select,
      has_column_privilege(
        'authenticated', 'public.employees', 'name', 'UPDATE'
      ) AS employee_safe_update,
      NOT EXISTS (
        SELECT 1
        FROM information_schema.role_table_grants
        WHERE table_schema = 'public'
          AND table_name IN (
            'stock_opname_sessions', 'stock_opname_items',
            'attendance_records', 'transactions', 'transaction_items',
            'cash_shifts', 'cash_shift_movements'
          )
          AND grantee IN ('anon', 'authenticated')
          AND privilege_type IN (
            'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'
          )
      ) AS direct_writes_closed,
      (
        SELECT p.prosecdef
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname = 'get_daily_summaries'
          AND pg_get_function_identity_arguments(p.oid) = 'p_days integer'
      ) AS daily_summaries_definer,
      NOT has_table_privilege('authenticated', 'public.user_pins', 'SELECT')
        AS user_pins_closed,
      NOT has_table_privilege('anon', 'public.user_pins', 'SELECT')
        AS user_pins_anon_closed,
      NOT has_table_privilege('authenticated', 'public.pin_proofs', 'SELECT')
        AS pin_proofs_closed,
      NOT has_column_privilege(
        'authenticated', 'public.employees', 'pin_failed_count', 'SELECT'
      ) AS pin_failed_closed,
      NOT has_column_privilege(
        'authenticated', 'public.employees', 'pin_locked_until', 'SELECT'
      ) AS pin_locked_closed,
      NOT has_column_privilege(
        'authenticated', 'public.employees', 'pin_must_change', 'SELECT'
      ) AS pin_must_change_closed,
      NOT EXISTS (
        SELECT 1 FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'verify_employee_pin'
      ) AS legacy_verify_gone;
  `)
).rows[0];
const dataHardeningOk = Object.values(dataHardening).every(Boolean);
if (!dataHardeningOk) {
  console.log(`HARDENING PK-03 TIDAK LENGKAP: ${JSON.stringify(dataHardening)}`);
}

const sharedRegister = (await db.query(`
  SELECT
    to_regclass('public.idx_cash_shifts_one_open_per_cashier') IS NULL AS cashier_index_gone,
    to_regclass('public.idx_cash_shifts_one_open_per_register') IS NOT NULL AS register_index_kept,
    to_regprocedure('public.record_expense_v1(uuid,integer,text,text,text,text)') IS NULL
      AND to_regprocedure('public.record_expense_v1(uuid,integer,text,text,text,text,uuid)') IS NOT NULL
      AS record_signature_ok,
    to_regprocedure('public.resolve_expense_shift(uuid,uuid)') IS NULL
      AND to_regprocedure('public.resolve_expense_shift(uuid,uuid,uuid)') IS NOT NULL
      AS resolver_signature_ok,
    NOT has_function_privilege('anon', to_regprocedure('public.resolve_expense_shift(uuid,uuid,uuid)'), 'EXECUTE')
      AND NOT has_function_privilege('authenticated', to_regprocedure('public.resolve_expense_shift(uuid,uuid,uuid)'), 'EXECUTE')
      AS resolver_private,
    (SELECT pg_get_function_result(oid) LIKE '%locked_until timestamp with time zone%'
       AND NOT has_function_privilege('anon', oid, 'EXECUTE')
       AND NOT has_function_privilege('authenticated', oid, 'EXECUTE')
       AND has_function_privilege('service_role', oid, 'EXECUTE')
     FROM pg_proc WHERE oid = to_regprocedure('public.private_device_employees(uuid)'))
      AS roster_contract_ok;
`)).rows[0];
const sharedRegisterOk = Object.values(sharedRegister).every(Boolean);
console.log(sharedRegisterOk ? 'OK   indeks, signature, dan ACL laci bersama'
  : `LACI BERSAMA TIDAK LENGKAP: ${JSON.stringify(sharedRegister)}`);

if (
  missingT.length || missingF.length || missingRpc.length ||
  missingTable.length || !savedOrdersRlsOk || !dataHardeningOk || !sharedRegisterOk
) {
  process.exit(1);
}

try {
  const enforceState = (
    await db.query(`
      SELECT
        EXISTS (
          SELECT 1 FROM pg_trigger
          WHERE tgname = 'trg_enforce_phase3_transaction_context'
            AND NOT tgisinternal
        ) AS enforcement_trigger,
        EXISTS (
          SELECT 1 FROM pg_trigger
          WHERE tgname IN (
            'trg_assign_default_register_to_legacy_shift',
            'trg_assign_register_from_legacy_shift'
          ) AND NOT tgisinternal
        ) AS compatibility_trigger,
        (SELECT COALESCE(bool_and(require_open_shift), TRUE)
         FROM public.stores) AS all_stores_require_shift
    `)
  ).rows[0];
  if (
    !enforceState.enforcement_trigger ||
    enforceState.compatibility_trigger ||
    !enforceState.all_stores_require_shift
  ) {
    throw new Error('trigger Enforce/compatibility tidak berada pada state final');
  }
  console.log('OK   Phase 3 Enforce aktif di snapshot final');
} catch (error) {
  console.log('FAIL Phase 3 Enforce:', error.message);
  process.exit(1);
}
console.log('PASS semua tabel & fungsi (skema + pemakaian aplikasi) tersedia.');
