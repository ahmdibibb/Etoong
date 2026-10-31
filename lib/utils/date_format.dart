import 'package:intl/intl.dart';

/// Satu sumber format tanggal & waktu untuk seluruh aplikasi.
///
/// Sebelumnya `DateFormat('HH:mm')` ditulis ulang 14 kali, `'dd MMM yyyy,
/// HH:mm'` 7 kali, dan seterusnya — membuat setiap rebuild menyusun ulang
/// `DateFormat` yang sama, dan membuat format antar layar mudah menyimpang.
///
/// Objek `DateFormat` bersifat immutable, jadi aman dipakai bersama sebagai
/// `static final`. Format yang sensitif terhadap nama bulan/hari punya dua
/// varian: tanpa locale (mengikuti `Intl.getCurrentLocale()`) dan varian
/// `Id` yang eksplisit Bahasa Indonesia — perilaku lama dipertahankan
/// per pemanggil.
class AppDateFormat {
  AppDateFormat._();

  // ── Waktu ──
  static final DateFormat timeHm = DateFormat('HH:mm');
  static final DateFormat timeHmId = DateFormat('HH:mm', 'id_ID');

  // ── Tanggal singkat ──
  static final DateFormat dateShort = DateFormat('dd MMM yyyy');
  static final DateFormat dateShortId = DateFormat('dd MMM yyyy', 'id_ID');

  static final DateFormat dateTimeShort = DateFormat('dd MMM yyyy, HH:mm');
  static final DateFormat dateTimeShortId = DateFormat(
    'dd MMM yyyy, HH:mm',
    'id_ID',
  );

  // ── Tanggal panjang ──
  static final DateFormat dateLong = DateFormat('dd MMMM yyyy');
  static final DateFormat dateLongId = DateFormat('dd MMMM yyyy', 'id_ID');

  static final DateFormat dayDateLong = DateFormat('EEEE, dd MMMM yyyy');
  static final DateFormat dayDateLongId = DateFormat(
    'EEEE, dd MMMM yyyy',
    'id_ID',
  );

  static final DateFormat dayDateLongN = DateFormat('EEEE, d MMMM yyyy');
  static final DateFormat dayDateLongNId = DateFormat(
    'EEEE, d MMMM yyyy',
    'id_ID',
  );

  // ── Bulan ──
  static final DateFormat monthYear = DateFormat('MMMM yyyy');
  static final DateFormat monthYearId = DateFormat('MMMM yyyy', 'id_ID');

  // ── Untuk nama berkas / id ──
  static final DateFormat compactDate = DateFormat('yyyyMMdd');
  static final DateFormat compactDateTimestamp = DateFormat(
    'yyyyMMdd-HHmmss',
  );
}