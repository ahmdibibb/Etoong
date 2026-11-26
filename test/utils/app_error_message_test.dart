import 'dart:async';
import 'dart:io';

import 'package:etoong/utils/app_error_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pola yang tidak boleh muncul di teks yang dibaca pengguna.
final _leaks = <String, RegExp>{
  'nama kelas exception': RegExp(r'PostgrestException|AuthException'),
  'penanda pgrst': RegExp(r'pgrst', caseSensitive: false),
  'skema tabel': RegExp(r'public\.'),
  'constraint': RegExp(r'constraint|violates', caseSensitive: false),
  'kode SQLSTATE': RegExp(r'SQLSTATE|\b\d{5}\b'),
  'uuid': RegExp(
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
  ),
  'garis bawah pada kata': RegExp(r'\w_\w'),
};

void _expectNoLeak(String text) {
  _leaks.forEach((label, pattern) {
    expect(
      pattern.hasMatch(text),
      isFalse,
      reason: 'teks "$text" membocorkan $label',
    );
  });
}

PostgrestException _pg(String code, String message) =>
    PostgrestException(message: message, code: code);

void main() {
  group('jaringan dan timeout', () {
    final cases = <String, Object>{
      'SocketException': const SocketException('failed'),
      'TimeoutException': TimeoutException('timeout'),
      'ClientException': ClientException('Failed host lookup: api.etoong.id'),
      'Connection closed': Exception('Connection closed before full header'),
      'XMLHttpRequest': Exception('XMLHttpRequest error.'),
    };

    cases.forEach((label, error) {
      test('$label memakai pesan koneksi', () {
        final message = userMessage(error);

        expect(message, 'Tidak ada koneksi. Periksa jaringan lalu coba lagi.');
        expect(message, contains('coba lagi'));
        expect(message, isNot(contains('tidak berhak')));
        _expectNoLeak(message);
      });
    });
  });

  group('sesi berakhir', () {
    final cases = <String, Object>{
      'AuthException': const AuthException('invalid claim'),
      'kode 401': _pg('401', 'JWT expired'),
      'kode PGRST301': _pg('PGRST301', 'JWT expired'),
      'pesan JWT expired': _pg('400', 'JWT expired at 2026-11-20'),
    };

    cases.forEach((label, error) {
      test('$label memakai pesan sesi berakhir', () {
        final message = userMessage(error);

        expect(message, 'Sesi Anda berakhir. Masuk lagi.');
        _expectNoLeak(message);
      });
    });
  });

  group('izin ditolak', () {
    test('42501 memakai pesan izin yang diberikan', () {
      final message = userMessage(
        _pg('42501', 'Akses ditolak: izin store.tax diperlukan'),
        permissionDenied:
            'Hanya Pemilik atau Manajer yang dapat menghapus pengeluaran.',
      );

      expect(
        message,
        'Hanya Pemilik atau Manajer yang dapat menghapus pengeluaran.',
      );
      _expectNoLeak(message);
    });

    test('42501 tanpa pesan khusus memakai teks umum', () {
      final message = userMessage(_pg('42501', 'Akses ditolak'));

      expect(message, 'Anda tidak berhak melakukan tindakan ini.');
      expect(message, contains('tidak berhak'));
      expect(message, isNot(contains('coba lagi')));
      _expectNoLeak(message);
    });
  });

  group('kode galat lain', () {
    test('23505 menjadi pesan duplikat', () {
      final message = userMessage(
        _pg('23505', 'duplicate key value violates unique constraint'),
      );

      expect(message, 'Data ini sudah ada.');
      _expectNoLeak(message);
    });

    test('23503 menjadi pesan relasi', () {
      final message = userMessage(_pg('23503', 'Cabang % tidak ditemukan'));

      expect(
        message,
        'Data ini masih dipakai di tempat lain, jadi belum bisa dihapus.',
      );
      _expectNoLeak(message);
    });

    test('429 menjadi pesan batas laju', () {
      final message = userMessage(_pg('429', 'Too many requests'));

      expect(
        message,
        'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
      );
      expect(message, contains('coba lagi'));
      _expectNoLeak(message);
    });

    test('53400 menjadi pesan batas laju yang sama', () {
      final message = userMessage(
        _pg('53400', 'Terlalu banyak aksi perangkat'),
      );

      expect(
        message,
        'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
      );
      _expectNoLeak(message);
    });

    test('0A000 meminta memperbarui aplikasi', () {
      final message = userMessage(
        _pg('0A000', 'Upgrade aplikasi diperlukan: tutup shift v3'),
      );

      expect(message, 'Perbarui aplikasi untuk melanjutkan.');
      _expectNoLeak(message);
    });

    test('P0002 memakai pesan tidak ditemukan yang diberikan', () {
      final message = userMessage(
        _pg('P0002', 'Pengeluaran tidak ditemukan'),
        notFound: 'Pengeluaran tidak ditemukan.',
      );

      expect(message, 'Pengeluaran tidak ditemukan.');
      _expectNoLeak(message);
    });

    test('P0002 tanpa pesan khusus memakai teks umum', () {
      final message = userMessage(_pg('P0002', 'Pengeluaran tidak ditemukan'));

      expect(message, 'Data yang Anda cari tidak ditemukan.');
      _expectNoLeak(message);
    });
  });

  group('pesan bisnis server diteruskan', () {
    const otherOpener =
        'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.';

    test('penolakan laci orang lain tampil di jual, kas, dan pengeluaran', () {
      for (final code in ['P0001', '42501']) {
        final message = userMessage(_pg(code, otherOpener));
        expect(message, otherOpener);
        _expectNoLeak(message);
      }
    });

    test('pengelola mendapat pesan saat menonaktifkan laci terakhir', () {
      const lastRegister = 'Cabang harus punya minimal satu laci aktif.';
      expect(userMessage(_pg('23514', lastRegister)), lastRegister);
    });

    final cases = <String, String>{
      '23514': 'Stok tidak cukup untuk produk Kopi Susu',
      '22023': 'Nama usaha wajib diisi.',
      '23505': 'Nama produk sudah dipakai di toko ini.',
      'P0001': 'Buka kasir dulu sebelum mencatat pengeluaran.',
      '22000': 'Pesanan sudah dibatalkan.',
      '40001': 'Data item sudah berubah. Muat ulang sebelum menyimpan.',
    };

    cases.forEach((code, serverText) {
      test('$code memakai teks server apa adanya', () {
        final message = userMessage(_pg(code, serverText));

        expect(message, serverText);
        _expectNoLeak(message);
      });
    });
  });

  group('teks teknis tidak pernah lolos', () {
    final dirty = <String, String>{
      'nama kolom': 'null value in column "store_id"',
      'nama constraint':
          'violates foreign key constraint transactions_store_id_fkey',
      'SQL': 'syntax error at or near SELECT',
      'UUID': 'row 3f2b9c1a-4d5e-4f6a-8b7c-9d0e1f2a3b4c not found',
      'kode internal': 'payload_hash wajib diisi',
      'baris baru': 'gagal\npada tabel',
    };

    dirty.forEach((label, serverText) {
      test('$label pada 23514 jatuh ke pesan umum kode itu', () {
        final message = userMessage(_pg('23514', serverText));

        expect(message, 'Periksa kembali isian Anda, lalu simpan lagi.');
        _expectNoLeak(message);
      });
    });

    test('22023 dengan teks teknis jatuh ke pesan periksa isian', () {
      final message = userMessage(_pg('22023', 'payload_hash wajib diisi'));

      expect(message, 'Periksa kembali isian Anda, lalu simpan lagi.');
      _expectNoLeak(message);
    });

    test('23505 dengan teks teknis jatuh ke pesan duplikat bawaan', () {
      final message = userMessage(
        _pg('23505', 'duplicate key value violates unique constraint'),
      );

      expect(message, 'Data ini sudah ada.');
      _expectNoLeak(message);
    });
  });

  group('fallback', () {
    test('objek yang tidak dikenal memakai pesan umum', () {
      final message = userMessage(Exception('boom'));

      expect(message, 'Terjadi kesalahan. Coba lagi.');
      _expectNoLeak(message);
    });

    test('null tetap menghasilkan pesan umum', () {
      expect(userMessage(null), 'Terjadi kesalahan. Coba lagi.');
    });

    test('galat yang dibungkus Exception tetap membaca kode', () {
      final message = userMessage(
        Exception(
          'PostgrestException(message: Akses ditolak, code: 42501, details: null)',
        ),
        permissionDenied: 'Hanya Pemilik yang boleh menghapus.',
      );

      expect(message, 'Hanya Pemilik yang boleh menghapus.');
      _expectNoLeak(message);
    });
  });

  group('pembeda pesan', () {
    test('izin dan coba lagi tidak pernah tertukar', () {
      final denied = userMessage(_pg('42501', 'Akses ditolak'));
      final network = userMessage(const SocketException('failed'));

      expect(denied, contains('tidak berhak'));
      expect(denied, isNot(contains('coba lagi')));
      expect(network, contains('coba lagi'));
      expect(network, isNot(contains('tidak berhak')));
    });
  });
}
