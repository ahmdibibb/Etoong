import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

bool isRevokedDeviceSession(String? code, String? message) =>
    code == '42501' &&
    (message == 'Sesi perangkat sudah dicabut' ||
        message == 'Sesi perangkat tidak aktif');

/// Pesan galat yang aman ditampilkan ke pengguna.
///
/// Satu pintu masuk untuk seluruh aplikasi. Kode dibaca langsung dari
/// [PostgrestException.code], bukan dicari di dalam `toString()`. Teks server
/// hanya diteruskan untuk kode yang dipakai RPC kita untuk pesan bisnis
/// berbahasa Indonesia, dan hanya bila teksnya bersih. Selain itu pesan umum.
String userMessage(
  Object? error, {
  String? permissionDenied,
  String? notFound,
  String fallback = _generic,
}) {
  if (isNetworkError(error)) {
    return 'Tidak ada koneksi. Periksa jaringan lalu coba lagi.';
  }
  if (error is AuthException) {
    return _sessionExpired;
  }
  if (error case FunctionException(
    status: 400,
    details: {'error': final String message},
  )) {
    if (message == _weakPinMessage || message == _duplicateEmployeeNumber) {
      return message;
    }
  }

  final code = errorCode(error);
  final serverText = _messageOf(error);

  if (code == '401' ||
      code == 'PGRST301' ||
      serverText.contains('JWT expired')) {
    return _sessionExpired;
  }

  switch (code) {
    case '42501':
      if (serverText == _otherRegisterOpener) return _otherRegisterOpener;
      return permissionDenied ?? 'Anda tidak berhak melakukan tindakan ini.';
    case '23505':
      return _isClean(serverText) ? serverText : 'Data ini sudah ada.';
    case '23503':
      return 'Data ini masih dipakai di tempat lain, jadi belum bisa dihapus.';
    case '429':
    case '53400':
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
    case '0A000':
      return 'Perbarui aplikasi untuk melanjutkan.';
    case 'P0002':
      return notFound ?? 'Data yang Anda cari tidak ditemukan.';
    case '23514':
    case '22023':
      return _isClean(serverText) ? serverText : _invalidInput;
    case 'P0001':
    case '22000':
    case '40001':
      return _isClean(serverText) ? serverText : _generic;
    default:
      return fallback;
  }
}

const _sessionExpired = 'Sesi Anda berakhir. Masuk lagi.';
const _invalidInput = 'Periksa kembali isian Anda, lalu simpan lagi.';
const _generic = 'Terjadi kesalahan. Coba lagi.';
const _otherRegisterOpener =
    'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.';
const _weakPinMessage =
    'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.';
const _duplicateEmployeeNumber = 'NIP sudah dipakai karyawan lain.';

const _networkMarkers = <String>[
  'SocketException',
  'ClientException',
  'Failed host lookup',
  'Connection closed',
  'TimeoutException',
  'XMLHttpRequest',
];

/// `true` bila galat berasal dari jaringan atau waktu tunggu habis.
///
/// Jejak jaringan dari galat yang dibungkus SDK dikenali dari penanda teksnya.
bool isNetworkError(Object? error) {
  if (error is SocketException || error is TimeoutException) return true;
  final text = error?.toString() ?? '';
  return _networkMarkers.any(text.contains);
}

/// Kode galat PostgREST, atau string kosong bila tidak ada.
///
/// Dipakai pemanggil yang butuh membedakan jenis kegagalan, bukan menampilkan
/// teks. Membaca [PostgrestException.code] langsung, bukan mencari angka di
/// dalam pesan.
String errorCode(Object? error) {
  if (error is PostgrestException) return error.code ?? '';
  final match = _wrappedCode.firstMatch(error?.toString() ?? '');
  return match?.group(1) ?? '';
}

final _wrappedCode = RegExp(r'code:\s*([0-9A-Za-z]+)');

String _messageOf(Object? error) {
  if (error is PostgrestException) return error.message;
  final match = RegExp(
    r'message:\s*([^,\n]+)',
  ).firstMatch(error?.toString() ?? '');
  return match?.group(1)?.trim() ?? '';
}

/// Teks server hanya diteruskan bila berbentuk kalimat biasa.
///
/// Menolak teks yang memuat nama kolom, nama constraint, potongan SQL, atau
/// UUID, karena itu semua adalah kebocoran teknis.
bool _isClean(String text) {
  if (text.isEmpty || text.length > 200 || text.contains('\n')) return false;
  const banned = <String>[
    'violates',
    'constraint',
    'relation',
    'column',
    'syntax',
    'sql',
    'null value',
    'duplicate key',
    'pgrst',
  ];
  final lower = text.toLowerCase();
  if (banned.any(lower.contains) || _oldCashierTerm.hasMatch(lower)) {
    return false;
  }
  if (text.contains('_') ||
      text.contains('{') ||
      text.contains('}') ||
      text.contains('"')) {
    return false;
  }
  return !_uuid.hasMatch(text);
}

final _uuid = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
);

final _oldCashierTerm = RegExp(r'\bshift\b');
