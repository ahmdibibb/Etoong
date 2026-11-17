import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RekapKasRepository.serverMessage', () {
    test('42501 memakai pesan izin sesuai tindakan', () {
      final message = RekapKasRepository.serverMessage(
        Exception(
          'PostgrestException(message: Akses ditolak, code: 42501, details: null)',
        ),
        permissionDenied:
            'Hanya Pemilik atau Manajer yang dapat menghapus pengeluaran.',
      );

      expect(
        message,
        'Hanya Pemilik atau Manajer yang dapat menghapus pengeluaran.',
      );
    });

    test('0A000 meminta pengguna memperbarui aplikasi', () {
      final message = RekapKasRepository.serverMessage(
        Exception(
          'PostgrestException(message: Upgrade aplikasi, code: 0A000, details: null)',
        ),
      );

      expect(message, 'Perbarui aplikasi untuk melanjutkan.');
    });

    test('P0002 memakai pesan data tidak ditemukan sesuai tindakan', () {
      final message = RekapKasRepository.serverMessage(
        Exception(
          'PostgrestException(message: Pengeluaran tidak ditemukan, code: P0002, details: null)',
        ),
        notFound: 'Pengeluaran tidak ditemukan.',
      );

      expect(message, 'Pengeluaran tidak ditemukan.');
    });

    test('23514 mempertahankan pesan validasi server', () {
      final message = RekapKasRepository.serverMessage(
        Exception(
          'PostgrestException(message: Hanya pengeluaran hari ini yang bisa dihapus, code: 23514, details: null)',
        ),
      );

      expect(message, 'Hanya pengeluaran hari ini yang bisa dihapus');
    });
  });
}
