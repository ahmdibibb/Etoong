/// Katalog izin operasi yang ditegakkan di server oleh RPC Phase 2.
///
/// Daftar kunci di sini HARUS sama dengan isi tabel
/// `public.store_role_permissions`. Client hanya memakai salinan ini untuk
/// menyembunyikan/menonaktifkan tombol; keputusan akhir tetap di server
/// (`require_store_permission`).
library;

class Perm {
  Perm._();

  static const String storeSettings = 'store.settings';
  static const String storeTax = 'store.tax';
  static const String staffManage = 'staff.manage';

  static const String posSell = 'pos.sell';
  static const String posVoid = 'pos.void';
  static const String posDiscount = 'pos.discount';

  static const String reportsView = 'reports.view';

  static const String productsManage = 'products.manage';
  static const String productsPriceEdit = 'products.price.edit';
  static const String productsDelete = 'products.delete';

  static const String purchasingManage = 'purchasing.manage';
  static const String purchasingReceive = 'purchasing.receive';

  static const String inventoryView = 'inventory.view';
  static const String inventoryAdjust = 'inventory.adjust';

  static const String expensesRecord = 'expenses.record';
  static const String expensesManage = 'expenses.manage';

  static const String opnameCount = 'opname.count';
  static const String opnameReview = 'opname.review';
  static const String opnameApprove = 'opname.approve';
  static const String opnamePost = 'opname.post';
  static const String opnameException = 'opname.exception';

  static const String shiftOpen = 'shift.open';
  static const String shiftClose = 'shift.close';
  static const String shiftManage = 'shift.manage';
  static const String shiftCashMovement = 'shift.cash_movement';

  static const String attendanceView = 'attendance.view';
  static const String attendanceManage = 'attendance.manage';
  static const String attendanceClock = 'attendance.clock';
  static const String attendanceReport = 'attendance.report';

  /// Label manusiawi untuk ditampilkan di layar kelola akses.
  static const Map<String, String> labels = {
    storeSettings: 'Ubah pengaturan toko',
    storeTax: 'Ubah pengaturan pajak',
    staffManage: 'Kelola staf & akses',
    posSell: 'Melakukan penjualan',
    posVoid: 'Membatalkan transaksi',
    posDiscount: 'Memberi diskon',
    reportsView: 'Melihat laporan',
    productsManage: 'Kelola produk',
    productsPriceEdit: 'Mengubah harga jual',
    productsDelete: 'Menonaktifkan dan menghapus produk',
    purchasingManage: 'Kelola pembelian',
    purchasingReceive: 'Menerima barang',
    inventoryView: 'Melihat stok & mutasi',
    inventoryAdjust: 'Menyesuaikan stok',
    expensesRecord: 'Mencatat pengeluaran',
    expensesManage: 'Mengelola & menghapus pengeluaran',
    opnameCount: 'Menghitung stok opname',
    opnameReview: 'Mereview stok opname',
    opnameApprove: 'Menyetujui stok opname',
    opnamePost: 'Memposting stok opname',
    opnameException: 'Mengizinkan selisih tanpa hitung ulang',
    shiftOpen: 'Membuka kasir',
    shiftClose: 'Menutup kasir',
    shiftManage: 'Mengelola laci kasir',
    shiftCashMovement: 'Mencatat kas masuk/keluar',
    attendanceView: 'Melihat data absensi',
    attendanceManage: 'Mengelola karyawan & cabang',
    attendanceClock: 'Mencatat clock in/out',
    attendanceReport: 'Melihat laporan absensi',
  };

  /// Kelompok izin per peran — salinan matriks server, dipakai UI untuk
  /// menjelaskan konsekuensi peran sebelum pemilik menyimpannya.
  static const Map<String, List<String>> rolePermissions = {
    'owner': [
      storeSettings,
      storeTax,
      staffManage,
      posSell,
      posVoid,
      posDiscount,
      reportsView,
      productsManage,
      productsPriceEdit,
      productsDelete,
      purchasingManage,
      purchasingReceive,
      inventoryView,
      inventoryAdjust,
      expensesRecord,
      expensesManage,
      opnameCount,
      opnameReview,
      opnameApprove,
      opnamePost,
      opnameException,
      shiftOpen,
      shiftClose,
      shiftManage,
      shiftCashMovement,
      attendanceView,
      attendanceManage,
      attendanceClock,
      attendanceReport,
    ],
    'manager': [
      staffManage,
      posSell,
      posVoid,
      posDiscount,
      reportsView,
      productsManage,
      productsPriceEdit,
      productsDelete,
      purchasingManage,
      purchasingReceive,
      inventoryView,
      inventoryAdjust,
      expensesRecord,
      expensesManage,
      opnameCount,
      opnameReview,
      opnameApprove,
      opnamePost,
      opnameException,
      shiftOpen,
      shiftClose,
      shiftManage,
      shiftCashMovement,
      attendanceView,
      attendanceManage,
      attendanceClock,
      attendanceReport,
    ],
    'cashier': [
      posSell,
      posDiscount,
      inventoryView,
      expensesRecord,
      shiftOpen,
      shiftClose,
      shiftCashMovement,
      attendanceView,
      attendanceClock,
    ],
    'warehouse': [
      productsManage,
      purchasingManage,
      purchasingReceive,
      inventoryView,
      inventoryAdjust,
      opnameCount,
      opnameReview,
      attendanceView,
      attendanceClock,
    ],
    'staff': [inventoryView, opnameCount, attendanceView, attendanceClock],
  };
}

/// Peran yang dikenal sistem.
class StoreRole {
  StoreRole._();

  static const String owner = 'owner';
  static const String manager = 'manager';
  static const String cashier = 'cashier';
  static const String warehouse = 'warehouse';
  static const String staff = 'staff';

  static const List<String> all = [owner, manager, cashier, warehouse, staff];

  /// Peran yang boleh diberikan pemilik lewat layar kelola akses.
  /// `owner` dan peran lama `staff` tidak dapat dipilih lagi (K50).
  static const List<String> assignable = [manager, cashier, warehouse];

  static const Map<String, String> labels = {
    owner: 'Pemilik',
    manager: 'Manajer',
    cashier: 'Kasir',
    warehouse: 'Gudang',
    staff: 'Staf (tidak dipakai lagi)',
  };

  static const Map<String, String> descriptions = {
    owner: 'Akses penuh termasuk pengaturan, pajak, dan kelola staf.',
    manager: 'Operasional harian: kasir, produk, pembelian, dan opname.',
    cashier: 'Kasir: jual, beri diskon, buka dan tutup kasir.',
    warehouse: 'Gudang: produk, pembelian, penerimaan, hitung opname.',
    staff: 'Staf: lihat stok dan bantu hitung opname.',
  };

  static String labelOf(String role) => labels[role] ?? role;
}
