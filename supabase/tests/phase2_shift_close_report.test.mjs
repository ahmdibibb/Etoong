// PK-02 (M2E): laporan tutup kasir, PIN tutup kasir, cetak, dan penutupan
// jalur lama. PGlite lokal, tanpa hosted.
//
// Keterbatasan yang disadari (dilaporkan apa adanya):
//  * PGlite memakai shim `extensions.crypt(pin, salt) -> pin`, jadi test ini
//    TIDAK menguji bcrypt; yang diuji hanya alur, kontrak, dan angka.
//  * PGlite berjalan pada satu koneksi, sehingga `Promise.all` menguji
//    serialisasi di dalam satu sesi, bukan isolasi FOR UPDATE antar koneksi
//    nyata. Konkurensi nyata hanya diuji di hosted (Fase B).
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  checkoutV2,
  closeShiftV3,
  createPhase2Database,
  expectError,
  getCloseReport,
  grantPinProof,
  openDefaultRegisterShift,
  previewClose,
  recordCashMovementV2,
  seedPin,
  seedStore,
  voidTransactionV2,
} from './phase2_helpers.mjs';

const PIN = '246810';
const KOPI = 18000;

async function openShift(db, ids, userId, openingCash, key) {
  await actAs(db, userId);
  const result = await openDefaultRegisterShift(db, ids, { openingCash, key });
  return result.rows[0].payload;
}

async function sale(db, ids, key, { qty = 1, method = 'Cash', cashierId } = {}) {
  await actAs(db, cashierId ?? ids.cashier);
  const result = await checkoutV2(db, ids, {
    method,
    key,
    cashierId,
    items: [{ product_id: ids.productTracked, quantity: qty }],
  });
  return result.rows[0].payload;
}

async function closeV3(db, shiftId, opts) {
  return closeShiftV3(db, shiftId, opts);
}

async function rawCloseV3(db, shiftId, opts) {
  const {
    closingCash,
    differenceReason = null,
    closingNotes = null,
    key,
    managerOverrideReason = null,
  } = opts;
  return db.query(
    `SELECT public.close_cash_shift_v3($1, $2, $3, $4, $5, $6) AS payload;`,
    [
      shiftId,
      closingCash,
      differenceReason,
      closingNotes,
      key,
      managerOverrideReason,
    ],
  );
}

async function verifyPin(db, pin, purpose) {
  const result = await db.query(
    `SELECT public.verify_my_pin($1, $2) AS result;`,
    [pin, purpose],
  );
  return result.rows[0].result;
}

async function shiftRow(db, shiftId) {
  const result = await db.query(
    `SELECT status, close_report, close_report_version, closed_at,
            expected_cash, closing_cash, cash_difference, difference_reason
     FROM public.cash_shifts WHERE id = $1;`,
    [shiftId],
  );
  return result.rows[0];
}

async function snapshotColumns(db, shiftId) {
  const result = await db.query(
    `SELECT opening_cash, cash_sales, non_cash_sales, voided_cash_total,
            prior_shift_void_cash, cash_in_total, cash_out_total,
            transaction_count, expected_cash, closing_cash, cash_difference,
            difference_reason, closing_notes
     FROM public.cash_shifts WHERE id = $1;`,
    [shiftId],
  );
  return result.rows[0];
}

async function count(db, sql, params = []) {
  const result = await db.query(sql, params);
  return Number(Object.values(result.rows[0])[0]);
}

// ── A. PIN sebagai syarat (step-up) ─────────────────────────────────────────

test('PK-02 A1: tanpa bukti PIN v3 ditolak 42501, shift tetap open', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '01' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-01');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  const error = await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-01' }),
    /Verifikasi PIN diperlukan/i,
  );
  assert.equal(error.code, '42501');

  const row = await shiftRow(db, shift.id);
  assert.equal(row.status, 'open');
  assert.equal(row.close_report, null);
  assert.equal(row.close_report_version, null);
});

test('PK-02 A2: PIN salah tidak menerbitkan bukti dan menaikkan failed_count', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '02' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-02');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  const wrong = await verifyPin(db, '000000', 'close_shift');
  assert.equal(wrong.ok, false);
  assert.equal(wrong.reason, 'wrong_pin');
  assert.equal(wrong.proof_id, undefined);
  assert.equal(wrong.remaining_attempts, 4);

  await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-02' }),
    /Verifikasi PIN diperlukan/i,
  );
  const failed = await count(
    db,
    `SELECT failed_count FROM public.user_pins WHERE user_id = $1;`,
    [ids.cashier],
  );
  assert.equal(failed, 1);
  assert.equal((await shiftRow(db, shift.id)).status, 'open');
});

test('PK-02 A3: bukti tujuan lain tidak dipakai untuk tutup shift', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '03' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-03');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  const proof = await verifyPin(db, PIN, 'void_transaction');
  assert.equal(proof.ok, true);
  assert.ok(proof.proof_id);

  await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-03' }),
    /Verifikasi PIN diperlukan/i,
  );
});

test('PK-02 A4: bukti kedaluwarsa ditolak 42501', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '04' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-04');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);
  await verifyPin(db, PIN, 'close_shift');
  await db.query(
    `UPDATE public.pin_proofs SET expires_at = now() - INTERVAL '1 second'
     WHERE user_id = $1 AND consumed_at IS NULL;`,
    [ids.cashier],
  );

  await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-04' }),
    /Verifikasi PIN diperlukan/i,
  );
});

test('PK-02 A5: bukti milik pengguna lain tidak berlaku', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '05' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-05');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);
  await verifyPin(db, PIN, 'close_shift');

  // Izin tutup laci tidak membuat bukti PIN orang lain berlaku.
  await actAs(db, ids.manager);
  await expectError(
    () =>
      rawCloseV3(db, shift.id, {
        closingCash: 50000,
        key: 'pk02-close-05',
      }),
    /Verifikasi PIN diperlukan/i,
  );
});

test('PK-02 A6: TTL bukti per tujuan (600 detik vs 60 detik)', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '06' });
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  const ttl = async (purpose) => {
    await verifyPin(db, PIN, purpose);
    const result = await db.query(
      `SELECT EXTRACT(EPOCH FROM (expires_at - now()))::INTEGER AS seconds
       FROM public.pin_proofs
       WHERE user_id = $1 AND purpose = $2 AND consumed_at IS NULL
       ORDER BY expires_at DESC LIMIT 1;`,
      [ids.cashier, purpose],
    );
    return result.rows[0].seconds;
  };

  const closeShiftTtl = await ttl('close_shift');
  assert.ok(closeShiftTtl >= 590 && closeShiftTtl <= 600, `close_shift ${closeShiftTtl}`);
  const forceTtl = await ttl('force_close_shift');
  assert.ok(forceTtl >= 590 && forceTtl <= 600, `force_close_shift ${forceTtl}`);
  const resetTtl = await ttl('reset_pin');
  assert.ok(resetTtl >= 50 && resetTtl <= 60, `reset_pin ${resetTtl}`);
  const voidTtl = await ttl('void_transaction');
  assert.ok(voidTtl >= 50 && voidTtl <= 60, `void_transaction ${voidTtl}`);
});

test('PK-02 A6b: satu bukti hidup per pengguna+tujuan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '07' });
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  const first = await verifyPin(db, PIN, 'close_shift');
  const second = await verifyPin(db, PIN, 'close_shift');
  assert.notEqual(first.proof_id, second.proof_id);

  const alive = await db.query(
    `SELECT id, consumed_at FROM public.pin_proofs
     WHERE user_id = $1 AND purpose = 'close_shift'
     ORDER BY id;`,
    [ids.cashier],
  );
  const unconsumed = alive.rows.filter((row) => row.consumed_at === null);
  assert.equal(unconsumed.length, 1, 'hanya satu bukti hidup per pengguna+tujuan');
  assert.equal(unconsumed[0].id, second.proof_id);

  // Bukti lama benar-benar tidak bisa dipakai lagi: bukti baru dikonsumsi,
  // bukti lama sudah ditandai terpakai sehingga tidak ada bukti tersisa.
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-07');
  await actAs(db, ids.cashier);
  await rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-07' });
  const remaining = await db.query(
    `SELECT count(*)::int AS c FROM public.pin_proofs
     WHERE user_id = $1 AND purpose = 'close_shift' AND consumed_at IS NULL;`,
    [ids.cashier],
  );
  assert.equal(remaining.rows[0].c, 0);
});

test('PK-02 A7: bukti sekali pakai untuk shift berikutnya', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '08' });
  await seedPin(db, ids.cashier, PIN);
  const first = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-08a');
  await actAs(db, ids.cashier);
  const proof = await verifyPin(db, PIN, 'close_shift');
  await rawCloseV3(db, first.id, { closingCash: 50000, key: 'pk02-close-08a' });

  const second = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-08b');
  await actAs(db, ids.cashier);
  const error = await expectError(
    () => rawCloseV3(db, second.id, { closingCash: 50000, key: 'pk02-close-08b' }),
    /Verifikasi PIN diperlukan/i,
  );
  assert.equal(error.code, '42501');

  const used = await db.query(
    `SELECT consumed_at FROM public.pin_proofs WHERE id = $1;`,
    [proof.proof_id],
  );
  assert.ok(used.rows[0].consumed_at, 'bukti pertama sudah terpakai');
});

// ── B. Laporan beku ─────────────────────────────────────────────────────────

test('PK-02 B8: tutup sukses mengisi close_report dan snapshot lama', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '11' });
  const shift = await openShift(db, ids, ids.cashier, 100000, 'pk02-open-11');
  await sale(db, ids, 'pk02-sale-11');
  await actAs(db, ids.cashier);
  await recordCashMovementV2(db, shift.id, 'cash_in', 5000, 'Modal', 'pk02-mv-11');

  const closed = (
    await closeV3(db, shift.id, { closingCash: 123000, key: 'pk02-close-11' })
  ).rows[0].payload;

  assert.equal(closed.status, 'closed');
  assert.equal(closed.close_report_version, 1);
  assert.equal(closed.idempotent_replay, false);
  assert.equal(closed.expected_cash, 100000 + KOPI + 5000);
  assert.equal(closed.close_report.schema_version, 1);
  assert.equal(closed.close_report.cash.expected_cash, closed.expected_cash);
  assert.equal(closed.close_report.cash.closing_cash, 123000);
  assert.equal(closed.close_report.shift.closed_by, ids.cashier);

  const row = await shiftRow(db, shift.id);
  assert.equal(row.status, 'closed');
  assert.equal(row.close_report_version, 1);
  assert.ok(row.close_report);
  assert.equal(row.expected_cash, closed.expected_cash);
  assert.equal(row.cash_difference, 0);
  assert.ok(row.closed_at);
});

test('PK-02 B8b: setiap kolom snapshot sama dengan nilai di close_report', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '15' });

  // Shift 1 ditutup lebih dulu supaya void-nya menjadi prior_shift_void_cash
  // pada shift 2 (angka bukan nol, jadi perbandingan benar-benar bermakna).
  const first = await openShift(db, ids, ids.cashier, 0, 'pk02-open-15a');
  const oldTx = await sale(db, ids, 'pk02-sale-15a');
  await actAs(db, ids.cashier);
  await closeV3(db, first.id, { closingCash: KOPI, key: 'pk02-close-15a' });

  const shift = await openShift(db, ids, ids.cashier, 100000, 'pk02-open-15b');
  await sale(db, ids, 'pk02-sale-15b-cash', { method: 'Cash' });
  await sale(db, ids, 'pk02-sale-15b-edc', { method: 'EDC' });
  const localVoid = await sale(db, ids, 'pk02-sale-15b-void', { method: 'Cash' });
  await actAs(db, ids.owner);
  await voidTransactionV2(db, localVoid.id, 'Salah input');
  await voidTransactionV2(db, oldTx.id, 'Void dari shift lama');
  await actAs(db, ids.cashier);
  await recordCashMovementV2(db, shift.id, 'cash_in', 5000, 'Modal', 'pk02-mv-15b');
  await recordCashMovementV2(db, shift.id, 'cash_out', 3000, 'Bensin', 'pk02-mv-15c');

  const closed = (
    await closeV3(db, shift.id, {
      closingCash: 100000,
      differenceReason: 'Kurang setor',
      closingNotes: 'Setor besok pagi',
      key: 'pk02-close-15b',
    })
  ).rows[0].payload;

  const snapshot = await snapshotColumns(db, shift.id);
  const cash = closed.close_report.cash;

  // Angka yang diuji memang tidak nol semua.
  assert.equal(snapshot.cash_sales, KOPI);
  assert.equal(snapshot.non_cash_sales, KOPI);
  assert.equal(snapshot.voided_cash_total, KOPI);
  assert.equal(snapshot.prior_shift_void_cash, KOPI);
  assert.equal(snapshot.cash_in_total, 5000);
  assert.equal(snapshot.cash_out_total, 3000);
  assert.equal(snapshot.transaction_count, 2);
  assert.equal(snapshot.expected_cash, 100000 + KOPI + 5000 - 3000 - KOPI);
  assert.equal(snapshot.cash_difference, 100000 - snapshot.expected_cash);
  assert.notEqual(snapshot.cash_difference, 0);

  assert.deepEqual(
    {
      opening_cash: snapshot.opening_cash,
      cash_sales: snapshot.cash_sales,
      non_cash_sales: snapshot.non_cash_sales,
      voided_cash_total: snapshot.voided_cash_total,
      prior_shift_void_cash: snapshot.prior_shift_void_cash,
      cash_in_total: snapshot.cash_in_total,
      cash_out_total: snapshot.cash_out_total,
      transaction_count: snapshot.transaction_count,
      expected_cash: snapshot.expected_cash,
      closing_cash: snapshot.closing_cash,
      cash_difference: snapshot.cash_difference,
      difference_reason: snapshot.difference_reason,
      closing_notes: snapshot.closing_notes,
    },
    {
      opening_cash: cash.opening_cash,
      cash_sales: cash.cash_sales,
      non_cash_sales: cash.non_cash_sales,
      voided_cash_total: cash.voided_cash_total,
      prior_shift_void_cash: cash.prior_shift_void_cash,
      cash_in_total: cash.cash_in_total,
      cash_out_total: cash.cash_out_total,
      transaction_count: cash.transaction_count,
      expected_cash: cash.expected_cash,
      closing_cash: cash.closing_cash,
      cash_difference: cash.cash_difference,
      difference_reason: cash.difference_reason,
      closing_notes: cash.closing_notes,
    },
    'snapshot cash_shifts identik dengan close_report.cash',
  );

  // Respons RPC juga harus membawa angka yang sama persis.
  for (const key of [
    'cash_sales',
    'non_cash_sales',
    'voided_cash_total',
    'prior_shift_void_cash',
    'cash_in_total',
    'cash_out_total',
    'transaction_count',
    'expected_cash',
    'cash_difference',
  ]) {
    assert.equal(closed[key], snapshot[key], `respons.${key} = snapshot.${key}`);
  }
});

test('PK-02 B8c: validasi selisih gagal setelah laporan dibangun tidak memakai bukti PIN', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '16' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-16');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  // Bukti hidup disiapkan lewat jalur nyata, lalu penutupan ditolak karena
  // alasan selisih kosong. Urutan v3 membangun laporan lebih dulu, jadi test
  // ini membuktikan bukti PIN tetap utuh setelah validasi gagal.
  const proof = await verifyPin(db, PIN, 'close_shift');
  assert.equal(proof.ok, true);

  const error = await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 49000, key: 'pk02-close-16' }),
    /Alasan selisih/i,
  );
  assert.equal(error.code, '23514');

  const stillAlive = await db.query(
    `SELECT consumed_at FROM public.pin_proofs WHERE id = $1;`,
    [proof.proof_id],
  );
  assert.equal(stillAlive.rows[0].consumed_at, null, 'bukti PIN tidak terpakai');
  assert.equal((await shiftRow(db, shift.id)).status, 'open');

  // Dengan alasan yang diisi, bukti yang sama dipakai tepat sekali.
  const closed = (
    await rawCloseV3(db, shift.id, {
      closingCash: 49000,
      differenceReason: 'Kurang setor',
      key: 'pk02-close-16b',
    })
  ).rows[0].payload;
  assert.equal(closed.cash_difference, -1000);

  const consumed = await db.query(
    `SELECT consumed_at FROM public.pin_proofs WHERE id = $1;`,
    [proof.proof_id],
  );
  assert.ok(consumed.rows[0].consumed_at, 'bukti dipakai saat penutupan berhasil');
});

test('PK-02 B9: get_shift_close_report mengembalikan laporan identik dua kali', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '12' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-12');
  await sale(db, ids, 'pk02-sale-12');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 68000, key: 'pk02-close-12' });

  const first = (await getCloseReport(db, shift.id)).rows[0].payload;
  const second = (await getCloseReport(db, shift.id)).rows[0].payload;
  assert.deepEqual(first.close_report, second.close_report);
  assert.equal(first.report_available, true);
  assert.equal(first.close_report_version, 1);
  assert.equal(first.ledger_check, null, 'Kasir tanpa reports.view');
});

test('PK-02 B10: cetak ulang setelah koreksi tidak mengubah laporan beku', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '13' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-13');
  const tx = await sale(db, ids, 'pk02-sale-13');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 68000, key: 'pk02-close-13' });

  const before = (await getCloseReport(db, shift.id)).rows[0].payload;
  await actAs(db, ids.owner);
  await voidTransactionV2(db, tx.id, 'Refund setelah tutup');
  const after = (await getCloseReport(db, shift.id)).rows[0].payload;

  assert.deepEqual(after.close_report, before.close_report);
  assert.ok(after.post_close_corrections.count > before.post_close_corrections.count);
  assert.ok(after.post_close_corrections.cash_effect < 0);
  assert.ok(after.ledger_check, 'Manajer punya reports.view');
});

test('PK-02 B11: close_report beku tidak dapat ditimpa', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '14' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-14');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-14' });

  const error = await expectError(
    () =>
      db.query(
        `UPDATE public.cash_shifts SET close_report = '{}'::jsonb WHERE id = $1;`,
        [shift.id],
      ),
    /beku|tertutup/i,
  );
  assert.equal(error.code, '0A000');
});

// ── C. Idempotency ──────────────────────────────────────────────────────────

test('PK-02 C12: replay mengembalikan idempotent_replay tanpa mengubah respons tersimpan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '21' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-21');
  await actAs(db, ids.cashier);
  const first = (
    await closeV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-21' })
  ).rows[0].payload;
  const proofsAfterFirst = await count(
    db,
    `SELECT count(*)::int FROM public.pin_proofs WHERE consumed_at IS NOT NULL;`,
  );

  const replay = (
    await rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-21' })
  ).rows[0].payload;

  assert.equal(replay.idempotent_replay, true);
  assert.equal(first.idempotent_replay, false);
  const { idempotent_replay: replayFlag, ...replayRest } = replay;
  const { idempotent_replay: firstFlag, ...firstRest } = first;
  assert.equal(replayFlag, true);
  assert.equal(firstFlag, false);
  assert.deepEqual(replayRest, firstRest, 'isi respons tersimpan tidak berubah');

  const receipts = await count(
    db,
    `SELECT count(*)::int FROM public.rpc_idempotency
     WHERE scope = 'close_cash_shift_v3';`,
  );
  assert.equal(receipts, 1);
  const stored = await db.query(
    `SELECT response->>'idempotent_replay' AS flag FROM public.rpc_idempotency
     WHERE scope = 'close_cash_shift_v3';`,
  );
  assert.equal(stored.rows[0].flag, 'false', 'respons tersimpan tidak diubah');
  const proofsNow = await count(
    db,
    `SELECT count(*)::int FROM public.pin_proofs WHERE consumed_at IS NOT NULL;`,
  );
  assert.equal(proofsNow, proofsAfterFirst, 'replay tidak mengonsumsi bukti baru');
});

test('PK-02 C13: replay dengan payload berbeda ditolak 23505', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '22' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-22');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-22' });

  const error = await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 49000, key: 'pk02-close-22' }),
    /CONFLICT/i,
  );
  assert.equal(error.code, '23505');
});

test('PK-02 C14: dua penutupan paralel hanya satu yang menutup', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '23' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-23');
  await sale(db, ids, 'pk02-sale-23');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);

  // Dua bukti berbeda, dua key berbeda. PGlite satu koneksi: yang diuji adalah
  // serialisasi, bukan isolasi FOR UPDATE antar koneksi nyata.
  const p1 = await verifyPin(db, PIN, 'close_shift');
  const p2 = await verifyPin(db, PIN, 'close_shift');
  assert.ok(p1.proof_id && p2.proof_id);

  // Selisih dibuat != 0 supaya `ledger_record_shift_variance` benar-benar
  // menulis entri `cash_variance` (entri hanya ada bila selisih != 0).
  const attempts = await Promise.allSettled([
    rawCloseV3(db, shift.id, {
      closingCash: 50000,
      differenceReason: 'Kurang setor',
      key: 'pk02-race-23a',
    }),
    rawCloseV3(db, shift.id, {
      closingCash: 50000,
      differenceReason: 'Kurang setor',
      key: 'pk02-race-23b',
    }),
  ]);
  const ok = attempts.filter((a) => a.status === 'fulfilled');
  const failed = attempts.filter((a) => a.status === 'rejected');
  assert.equal(ok.length, 1, 'tepat satu penutupan berhasil');
  assert.equal(failed.length, 1, 'satu penutupan gagal');
  assert.match(String(failed[0].reason.message), /Verifikasi PIN diperlukan|sudah ditutup/i);

  const receipts = await count(
    db,
    `SELECT count(*)::int FROM public.rpc_idempotency
     WHERE scope = 'close_cash_shift_v3';`,
  );
  assert.equal(receipts, 1);
  const variances = await count(
    db,
    `SELECT count(*)::int FROM public.financial_ledger_entries
     WHERE account = 'cash_variance' AND shift_id = $1;`,
    [shift.id],
  );
  assert.equal(variances, 1, 'entri cash_variance tidak dobel');
});

test('PK-02 C15: dua penutupan dengan key sama menjadi satu replay', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '24' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-24');
  await seedPin(db, ids.cashier, PIN);
  await actAs(db, ids.cashier);
  await verifyPin(db, PIN, 'close_shift');

  const results = await Promise.allSettled([
    rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-same-24' }),
    rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-same-24' }),
  ]);
  const payloads = results
    .filter((r) => r.status === 'fulfilled')
    .map((r) => r.value.rows[0].payload);
  assert.equal(payloads.length, 2);
  assert.equal(payloads.filter((p) => p.idempotent_replay === true).length, 1);
  assert.equal(payloads.filter((p) => p.idempotent_replay === false).length, 1);
  const receipts = await count(
    db,
    `SELECT count(*)::int FROM public.rpc_idempotency
     WHERE scope = 'close_cash_shift_v3';`,
  );
  assert.equal(receipts, 1);
});

// ── D. Izin ─────────────────────────────────────────────────────────────────

test('PK-02 D16: Staf tanpa shift.close tetap ditolak meski punya bukti PIN', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '31' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-31');
  await seedPin(db, ids.staff, PIN);
  await actAs(db, ids.staff);
  assert.equal((await verifyPin(db, PIN, 'close_shift')).ok, true);

  const error = await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-31' }),
    /Akses ditolak/i,
  );
  assert.equal(error.code, '42501');
  assert.equal((await shiftRow(db, shift.id)).status, 'open');
});

test('PK-02 D17: bukti tutup paksa lama tidak mensyaratkan alasan override', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '32' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-32');
  await seedPin(db, ids.manager, PIN);
  await actAs(db, ids.manager);
  await verifyPin(db, PIN, 'force_close_shift');

  const closed = (await rawCloseV3(db, shift.id, {
    closingCash: 50000, key: 'pk02-close-32',
  })).rows[0].payload;
  assert.equal(closed.status, 'closed');
  assert.equal(closed.close_report.shift.closed_by, ids.manager);
});

test('PK-02 D18: tutup paksa mencatat pin_purpose force_close_shift', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '33' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-33');
  await seedPin(db, ids.manager, PIN);
  await actAs(db, ids.manager);
  await verifyPin(db, PIN, 'force_close_shift');

  const closed = (
    await rawCloseV3(db, shift.id, {
      closingCash: 50000,
      key: 'pk02-close-33',
      managerOverrideReason: 'Kasir pulang',
    })
  ).rows[0].payload;
  assert.equal(closed.status, 'closed');

  const audit = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE target_id = $1 AND action = 'shift.closed'
     ORDER BY created_at DESC LIMIT 1;`,
    [shift.id],
  );
  assert.equal(audit.rows[0].detail.pin_purpose, 'force_close_shift');
  assert.equal(audit.rows[0].detail.manager_override_reason, 'Kasir pulang');
  assert.equal(audit.rows[0].detail.report_version, 1);
});

test('PK-02 D19: izin get_shift_close_report tiga arah', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '34' });
  const shift = await openShift(db, ids, ids.manager, 50000, 'pk02-open-34');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-34' });

  await actAs(db, ids.staff);
  await expectError(
    () => getCloseReport(db, shift.id),
    /Akses laporan tutup kasir ditolak/i,
  );

  await actAs(db, ids.cashier);
  const cashierView = (await getCloseReport(db, shift.id)).rows[0].payload;
  assert.equal(cashierView.report_available, true);
  assert.equal(cashierView.close_report.shift.opened_by, ids.manager);
  assert.equal(cashierView.ledger_check, null);

  await actAs(db, ids.manager);
  const managerView = (await getCloseReport(db, shift.id)).rows[0].payload;
  assert.ok(managerView.ledger_check, 'Manajer menerima blok rekonsiliasi');
});

test('PK-02 D20: shift beda toko menghasilkan P0002', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '35' });
  const b = await seedStore(db, { suffix: '36' });
  const shift = await openShift(db, a, a.cashier, 50000, 'pk02-open-35');
  await actAs(db, a.cashier);
  await closeV3(db, shift.id, { closingCash: 50000, key: 'pk02-close-35' });

  await actAs(db, b.owner);
  const error = await expectError(
    () => getCloseReport(db, shift.id),
    /tidak ditemukan/i,
  );
  assert.equal(error.code, 'P0002');
});

// ── E. Jalur lama tertutup ──────────────────────────────────────────────────

test('PK-02 E21: close_cash_shift_v2 menjadi stub 0A000', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '41' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-41');
  await actAs(db, ids.cashier);

  const error = await expectError(
    () =>
      db.query(
        `SELECT public.close_cash_shift_v2($1, 50000, NULL, NULL, 'pk02-v2-41', NULL);`,
        [shift.id],
      ),
    /close_cash_shift_v3/i,
  );
  assert.equal(error.code, '0A000');
  assert.equal((await shiftRow(db, shift.id)).status, 'open');
});

test('PK-02 E22: wrapper close_cash_shift 5 arg tetap 0A000', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '42' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-42');
  await actAs(db, ids.cashier);

  const error = await expectError(
    () =>
      db.query(`SELECT public.close_cash_shift($1, 50000, NULL, NULL, 'pk02-w-42');`, [
        shift.id,
      ]),
    /close_cash_shift_v3/i,
  );
  assert.equal(error.code, '0A000');
});

test('PK-02 E23: close_cash_shift_legacy_internal tanpa grant', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '43' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-43');
  const granted = await db.query(
    `SELECT has_function_privilege('authenticated',
       'public.close_cash_shift_legacy_internal(uuid,integer,text,text,text)',
       'EXECUTE') AS allowed;`,
  );
  assert.equal(granted.rows[0].allowed, false);

  await db.exec(`SET ROLE authenticated;`);
  try {
    await expectError(
      () =>
        db.query(
          `SELECT public.close_cash_shift_legacy_internal($1, 50000, NULL, NULL, 'pk02-legacy-43');`,
          [shift.id],
        ),
      /permission denied/i,
    );
  } finally {
    await db.exec('RESET ROLE;');
  }
});

test('PK-02 E24: UPDATE status closed langsung ditolak guard 42501', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '44' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'pk02-open-44');

  const error = await expectError(
    () =>
      db.query(`UPDATE public.cash_shifts SET status = 'closed' WHERE id = $1;`, [
        shift.id,
      ]),
    /close_cash_shift_v3/i,
  );
  assert.equal(error.code, '42501');
  assert.equal((await shiftRow(db, shift.id)).status, 'open');
});

test('PK-02 E25: INSERT cash_shifts berstatus closed langsung ditolak guard', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '45' });

  const error = await expectError(
    () =>
      db.query(
        `INSERT INTO public.cash_shifts
           (store_id, shift_number, status, opening_cash, opened_by)
         VALUES ($1, 'PK02-DIRECT-45', 'closed', 0, $2);`,
        [ids.store, ids.cashier],
      ),
    /close_cash_shift_v3/i,
  );
  assert.equal(error.code, '42501');
});

test('PK-02 E25b: GUC etoong.shift_close_rpc membuka jalur pemulihan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '46' });

  // `set_config(..., TRUE)` bersifat transaksi-lokal, jadi GUC dan INSERT harus
  // berada dalam satu transaksi eksplisit. Ini persis pola yang dipakai
  // `restore_rehearsal.mjs` saat memulihkan baris `cash_shifts` tertutup.
  await db.transaction(async (tx) => {
    await tx.query(`SELECT set_config('etoong.shift_close_rpc', 'on', TRUE);`);
    await tx.query(
      `INSERT INTO public.cash_shifts
         (store_id, shift_number, status, opening_cash, opened_by, closed_at)
       VALUES ($1, 'PK02-RESTORE-46', 'closed', 0, $2, now());`,
      [ids.store, ids.cashier],
    );
  });

  const restored = await count(
    db,
    `SELECT count(*)::int FROM public.cash_shifts
     WHERE shift_number = 'PK02-RESTORE-46' AND status = 'closed';`,
  );
  assert.equal(restored, 1);

  // GUC tidak bocor ke pernyataan berikutnya.
  const leaked = await db.query(
    `SELECT COALESCE(current_setting('etoong.shift_close_rpc', TRUE), '') AS value;`,
  );
  assert.notEqual(leaked.rows[0].value, 'on', 'GUC transaksi-lokal tidak bocor');

  // Tanpa GUC, UPDATE ke closed kembali ditolak.
  await expectError(
    () =>
      db.query(
        `UPDATE public.cash_shifts SET status = 'open' WHERE shift_number = 'PK02-RESTORE-46';`,
      ),
    /beku|tertutup/i,
  );
});

test('PK-02 E26: grant v3/preview/get_report untuk authenticated saja', async () => {
  const { db } = await createPhase2Database();
  const row = (
    await db.query(
      `SELECT
         has_function_privilege('anon',
           'public.close_cash_shift_v3(uuid,integer,text,text,text,text)',
           'EXECUTE') AS anon_v3,
         has_function_privilege('authenticated',
           'public.close_cash_shift_v3(uuid,integer,text,text,text,text)',
           'EXECUTE') AS auth_v3,
         has_function_privilege('anon',
           'public.preview_shift_close(uuid,integer)', 'EXECUTE') AS anon_preview,
         has_function_privilege('authenticated',
           'public.preview_shift_close(uuid,integer)', 'EXECUTE') AS auth_preview,
         has_function_privilege('anon',
           'public.get_shift_close_report(uuid)', 'EXECUTE') AS anon_report,
         has_function_privilege('authenticated',
           'public.get_shift_close_report(uuid)', 'EXECUTE') AS auth_report,
         has_function_privilege('authenticated',
           'public.private_build_shift_close_report(uuid,integer,text,text,uuid,timestamptz)',
           'EXECUTE') AS auth_helper;`,
    )
  ).rows[0];

  assert.deepEqual(row, {
    anon_v3: false,
    auth_v3: true,
    anon_preview: false,
    auth_preview: true,
    anon_report: false,
    auth_report: true,
    auth_helper: false,
  });
});

// ── F. Isi laporan ──────────────────────────────────────────────────────────

test('PK-02 F27: payments selalu tiga metode dan angkanya cocok', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '51' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-51');
  await sale(db, ids, 'pk02-sale-51-cash', { qty: 1, method: 'Cash' });
  await sale(db, ids, 'pk02-sale-51-edc', { qty: 2, method: 'EDC' });
  await actAs(db, ids.cashier);
  const closed = (
    await closeV3(db, shift.id, { closingCash: KOPI, key: 'pk02-close-51' })
  ).rows[0].payload;

  const payments = closed.close_report.payments;
  assert.equal(payments.methods.length, 3);
  assert.deepEqual(
    payments.methods.map((m) => m.method),
    ['Cash', 'EDC', 'Transfer'],
  );
  const cash = payments.methods.find((m) => m.method === 'Cash');
  const edc = payments.methods.find((m) => m.method === 'EDC');
  const transfer = payments.methods.find((m) => m.method === 'Transfer');
  assert.deepEqual(cash, { method: 'Cash', count: 1, gross: 18000, tax: 0, net: 18000 });
  assert.deepEqual(edc, { method: 'EDC', count: 1, gross: 36000, tax: 0, net: 36000 });
  assert.deepEqual(transfer, { method: 'Transfer', count: 0, gross: 0, tax: 0, net: 0 });
  assert.equal(payments.total_gross, 54000);
});

test('PK-02 F28: expenses memisahkan dana laci dan non-laci', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '52' });
  const shift = await openShift(db, ids, ids.cashier, 100000, 'pk02-open-52');
  await actAs(db, ids.owner);
  const category = (
    await db.query(
      `SELECT public.create_expense_category_v1('Operasional', NULL) AS payload;`,
    )
  ).rows[0].payload.id;

  await actAs(db, ids.cashier);
  await db.query(
    `SELECT public.record_expense_v1($1, $2, $3, $4, $5, $6);`,
    [category, 7000, 'Galon', 'drawer', 'pk02-exp-52a', null],
  );
  await db.query(
    `SELECT public.record_expense_v1($1, $2, $3, $4, $5, $6);`,
    [category, 3000, 'Parkir', 'non_drawer', 'pk02-exp-52b', 'Kas kecil'],
  );

  const closed = (
    await closeV3(db, shift.id, { closingCash: 93000, key: 'pk02-close-52' })
  ).rows[0].payload;
  const expenses = closed.close_report.expenses;

  assert.equal(expenses.drawer_total, 7000);
  assert.equal(expenses.non_drawer_total, 3000);
  assert.equal(expenses.total, 10000);
  assert.equal(expenses.attributed_only, true);
  assert.equal(expenses.items.length, 2);
  const drawer = expenses.items.find((i) => i.fund_source === 'drawer');
  assert.equal(drawer.category, 'Operasional');
  assert.equal(drawer.description, 'Galon');
  assert.equal(drawer.recorded_by_name, 'cashier 52');
  const nonDrawer = expenses.items.find((i) => i.fund_source === 'non_drawer');
  assert.equal(nonDrawer.fund_source_note, 'Kas kecil');
  // Pengeluaran laci juga terlihat di cash_out_total, bukan pengurangan ganda.
  assert.equal(closed.close_report.cash.cash_out_total, 7000);
});

test('PK-02 F29: items_sold hanya transaksi completed dan digabung per nama', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '53' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-53');
  await sale(db, ids, 'pk02-sale-53-a');
  const toVoid = await sale(db, ids, 'pk02-sale-53-b');
  await actAs(db, ids.owner);
  await voidTransactionV2(db, toVoid.id, 'Salah input');
  await actAs(db, ids.cashier);

  const closed = (
    await closeV3(db, shift.id, { closingCash: KOPI, key: 'pk02-close-53' })
  ).rows[0].payload;
  const items = closed.close_report.items_sold;

  assert.equal(items.line_count, 1);
  assert.equal(items.total_quantity, 1);
  assert.equal(items.total_subtotal, KOPI);
  assert.equal(items.lines[0].product_name, 'Kopi Susu');
  assert.equal(items.lines[0].is_service, false);
  assert.equal(closed.close_report.cash.transaction_count, 1);
});

test('PK-02 F30: voids memisahkan void lokal dan void dari shift lain', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '54' });
  const first = await openShift(db, ids, ids.cashier, 0, 'pk02-open-54a');
  const txOld = await sale(db, ids, 'pk02-sale-54a');
  await actAs(db, ids.cashier);
  await closeV3(db, first.id, { closingCash: KOPI, key: 'pk02-close-54a' });

  const second = await openShift(db, ids, ids.cashier, 0, 'pk02-open-54b');
  const txNew = await sale(db, ids, 'pk02-sale-54b');
  await actAs(db, ids.owner);
  await voidTransactionV2(db, txNew.id, 'Void lokal');
  await voidTransactionV2(db, txOld.id, 'Void lama');
  await actAs(db, ids.cashier);

  const closed = (
    await closeV3(db, second.id, {
      closingCash: 0,
      differenceReason: 'Void dibukukan setelah tutup',
      key: 'pk02-close-54b',
    })
  ).rows[0].payload;
  const voids = closed.close_report.voids;

  assert.equal(voids.items.length, 2);
  const carried = voids.items.filter((i) => i.carried === true);
  const local = voids.items.filter((i) => i.carried === false);
  assert.equal(carried.length, 1, 'void dari shift lama dibukukan sebagai carried');
  assert.equal(local.length, 1);
  assert.equal(carried[0].original_shift_number, first.shift_number);
  assert.equal(voids.voided_cash_total, KOPI);
  assert.equal(voids.prior_shift_void_cash, KOPI);
  assert.equal(closed.expected_cash, -KOPI);
});

test('PK-02 F31: tax memakai transactions.tax_amount yang tersimpan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '55' });
  await db.query(
    `UPDATE public.stores SET tax_enabled = TRUE, tax_rate = 10 WHERE id = $1;`,
    [ids.store],
  );
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-55');
  await sale(db, ids, 'pk02-sale-55');
  await actAs(db, ids.cashier);

  const closed = (
    await closeV3(db, shift.id, { closingCash: 19800, key: 'pk02-close-55' })
  ).rows[0].payload;
  const tax = closed.close_report.tax;
  assert.equal(tax.enabled, true);
  assert.equal(tax.total, 1800);
  assert.equal(tax.source, 'transactions.tax_amount');
  assert.equal(tax.is_estimate, false);
  assert.equal(closed.close_report.payments.total_tax, 1800);
});

test('PK-02 F32: saved_orders_warning hanya menghitung yang tersinkron', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '56' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-56');

  for (const [tableName, status] of [
    ['Meja 1', 'held'],
    ['Meja 2', 'draft'],
    ['Meja 3', 'resumed'],
    ['Meja 4', 'converted'],
    ['Meja 5', 'cancelled'],
  ]) {
    await db.query(
      `INSERT INTO public.saved_orders
         (store_id, created_by, table_name, items, total_amount, status)
       VALUES ($1, $2, $3, '[]'::jsonb, 5000, $4);`,
      [ids.store, ids.cashier, tableName, status],
    );
  }

  await actAs(db, ids.cashier);
  const closed = (
    await closeV3(db, shift.id, { closingCash: 0, key: 'pk02-close-56' })
  ).rows[0].payload;
  const warning = closed.close_report.saved_orders_warning;

  assert.equal(warning.synced_count, 3);
  assert.equal(warning.synced_total, 15000);
  assert.equal(warning.blocking, false);
  assert.equal(warning.label, 'sudah tersinkron');
});

test('PK-02 F33: transaction_count sama dengan transaksi completed', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '57' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-57');
  await sale(db, ids, 'pk02-sale-57-a');
  await sale(db, ids, 'pk02-sale-57-b');
  await actAs(db, ids.cashier);
  const closed = (
    await closeV3(db, shift.id, { closingCash: 2 * KOPI, key: 'pk02-close-57' })
  ).rows[0].payload;
  assert.equal(closed.transaction_count, 2);
  assert.equal(closed.close_report.cash.transaction_count, 2);
});

test('PK-02 F34: preview tidak menulis apa pun dan angkanya sama dengan final', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '58' });
  const shift = await openShift(db, ids, ids.manager, 10000, 'pk02-open-58');
  await sale(db, ids, 'pk02-sale-58', { cashierId: ids.manager });
  await actAs(db, ids.cashier);

  const snapshot = async () => ({
    proofs: await count(db, `SELECT count(*)::int FROM public.pin_proofs;`),
    receipts: await count(db, `SELECT count(*)::int FROM public.rpc_idempotency;`),
    logs: await count(db, `SELECT count(*)::int FROM public.store_activity_log;`),
    row: await shiftRow(db, shift.id),
  });
  const before = await snapshot();

  const preview = (await previewClose(db, shift.id, 28000)).rows[0].payload;
  const afterPreview = await snapshot();
  assert.deepEqual(afterPreview, before, 'pratinjau tidak menulis apa pun');
  assert.equal(preview.expected_cash, 28000);
  assert.equal(preview.cash_difference, 0);
  assert.equal(preview.difference_reason_required, false);
  assert.equal(preview.close_report.cash.closing_cash, 28000);

  const closed = (
    await closeV3(db, shift.id, { closingCash: 28000, key: 'pk02-close-58' })
  ).rows[0].payload;
  assert.equal(closed.expected_cash, preview.expected_cash);
  assert.deepEqual(
    closed.close_report.payments,
    preview.close_report.payments,
    'blok angka pratinjau sama dengan final',
  );
  assert.deepEqual(
    closed.close_report.items_sold,
    preview.close_report.items_sold,
  );
});

test('PK-02 F34b: preview menandai alasan selisih wajib saat selisih != 0', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '59' });
  const shift = await openShift(db, ids, ids.manager, 10000, 'pk02-open-59');
  await actAs(db, ids.cashier);
  const preview = (await previewClose(db, shift.id, 9000)).rows[0].payload;
  assert.equal(preview.cash_difference, -1000);
  assert.equal(preview.difference_reason_required, true);
  assert.equal(preview.difference_reason, null);

  const error = await expectError(
    () => rawCloseV3(db, shift.id, { closingCash: 9000, key: 'pk02-close-59' }),
    /Alasan selisih/i,
  );
  assert.equal(error.code, '23514');
});

test('PK-02 F35: preview untuk shift tertutup ditolak 0A000', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '60' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-60');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 0, key: 'pk02-close-60' });

  await actAs(db, ids.manager);
  const error = await expectError(
    () => previewClose(db, shift.id, 0),
    /sudah ditutup/i,
  );
  assert.equal(error.code, '0A000');
});

// ── G. Integritas ───────────────────────────────────────────────────────────

test('PK-02 G37: migration PK-02 dapat dijalankan dua kali', async () => {
  const { readFile } = await import('node:fs/promises');
  const url = new URL(
    '../migrations/20261117000000_phase2_13_shift_close_report.sql',
    import.meta.url,
  );
  const sql = await readFile(url, 'utf8');
  const { db } = await createPhase2Database();
  await db.exec(sql);

  const ids = await seedStore(db, { suffix: '61' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-61');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 0, key: 'pk02-close-61' });
  const report = (await getCloseReport(db, shift.id)).rows[0].payload;
  assert.equal(report.report_available, true);
});

test('PK-02 G38: laporan shift lama tanpa close_report tetap terbaca', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '62' });
  const shift = await openShift(db, ids, ids.cashier, 0, 'pk02-open-62');
  await actAs(db, ids.cashier);
  await closeV3(db, shift.id, { closingCash: 0, key: 'pk02-close-62' });
  // Simulasikan baris yang ditutup sebelum PK-02: kolom laporan kosong.
  // Trigger di memori dimatikan sementara agar keadaan historis dapat dibuat;
  // di database nyata baris seperti ini sudah ada sejak sebelum migration.
  await db.exec(`SET session_replication_role = replica;`);
  await db.query(
    `UPDATE public.cash_shifts
     SET close_report = NULL, close_report_version = NULL
     WHERE id = $1;`,
    [shift.id],
  );
  await db.exec(`SET session_replication_role = origin;`);

  const report = (await getCloseReport(db, shift.id)).rows[0].payload;
  assert.equal(report.report_available, false);
  assert.equal(report.close_report, null);
  assert.ok(report.post_close_corrections !== undefined);
});
