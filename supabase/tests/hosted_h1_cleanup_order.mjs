// Urutan hapus anak `stores` untuk cleanup smoke H1.
//
// Hanya `registers` memakai `ON DELETE RESTRICT` ke `stores`
// (phase3_register_foundation.sql:7); tabel lain `CASCADE`. Yang memakai
// RESTRICT ke `registers`: `cash_shifts`, `transactions`, dan
// `rpc_idempotency`; `rpc_idempotency.shift_id` juga RESTRICT ke
// `cash_shifts`. `cash_shift_movements` dihapus lebih dulu karena
// `shift_id` RESTRICT ke `cash_shifts`. Urutan ini diuji tanpa jaringan oleh
// `hosted_h1_cleanup_order.test.mjs`.
export const storeChildDeleteOrder = [
  'cash_shift_movements',
  'rpc_idempotency',
  'transactions',
  'cash_shifts',
  'registers',
];

// Tabel yang harus kosong untuk cabang fixture setelah toko dihapus.
// `product_categories` memakai `organization_id`, bukan `store_id`.
export const requiredAfterStoreTables = [
  'registers',
  'expense_categories',
  'product_categories',
  'store_members',
  'employee_branch_assignments',
  'registered_devices',
];
