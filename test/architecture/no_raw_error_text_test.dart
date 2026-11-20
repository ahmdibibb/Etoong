import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Situs yang boleh memakai teks galat mentah, beserta alasannya.
///
/// Setiap entri wajib punya alasan tertulis. Menambah entri tanpa alasan
/// membuat test ini gagal.
const _allowed = <String, String>{
  'lib/screens/auth/register_screen.dart:68':
      'errorMessage di sini adalah String hasil AuthNotifier.signUp, '
          'sudah dipetakan userMessage di providers/auth_provider.dart',
  'lib/screens/products/product_form_screen.dart:273':
      'errorMessage di sini adalah String hasil productsProvider atau '
          'stockAdjustmentProvider, sudah dipetakan userMessage',
};

final _errorInterpolation = RegExp(
  r'\$(e|err|error|errorMessage)\b|'
  r'\b(e|err|error|errorMessage)\.toString\(\)',
);

/// Nama panggilan yang tujuannya hanya mencatat, bukan menampilkan.
const _logCalls = <String>{
  'AppLogger.error',
  'AppLogger.info',
  'AppLogger.warning',
  'AppLogger.warn',
  'AppLogger.debug',
  'debugPrint',
};

class _Site {
  _Site(this.file, this.line, this.text, this.call);

  final String file;
  final int line;
  final String text;

  /// Panggilan terdekat yang membungkus interpolasi ini, misalnya `Text`.
  final String call;

  String get key => '$file:$line';

  bool get isLogOnly => _logCalls.contains(call);

  @override
  String toString() => '$key [$call]: ${text.trim()}';
}

/// Nama panggilan yang membungkus setiap posisi karakter pada [source].
///
/// Ditelusuri dengan tumpukan tanda kurung, bukan dengan menebak dari jarak
/// baris. Interpolasi di dalam `AppLogger.error(...)` dikenali sebagai log,
/// sedangkan `return e.toString();` tepat setelah logger tetap dihitung sebagai
/// teks yang bisa sampai ke pengguna.
List<String> _callStackAt(String source) {
  final names = <String>[];
  final stack = <String>[];
  final buffer = StringBuffer();

  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '(') {
      var name = buffer.toString().trimRight();
      final keep = RegExp(r'[A-Za-z0-9_$.]+$').firstMatch(name);
      stack.add(keep?.group(0) ?? '');
      names.add(stack.last);
      buffer.clear();
    } else if (ch == ')') {
      if (stack.isNotEmpty) stack.removeLast();
      names.add(stack.isEmpty ? '' : stack.last);
      buffer.clear();
    } else if (ch == ';' || ch == '{' || ch == '}') {
      names.add(stack.isEmpty ? '' : stack.last);
      buffer.clear();
    } else {
      names.add(stack.isEmpty ? '' : stack.last);
      buffer.write(ch);
    }
  }
  return names;
}

void main() {
  test('tidak ada galat mentah yang tampil ke pengguna', () {
    final root = Directory('lib');
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    expect(files, isNotEmpty, reason: 'lib/ tidak terbaca');

    final sites = <_Site>[];

    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/');
      final source = file.readAsStringSync();
      final calls = _callStackAt(source);
      final lines = source.split('\n');

      // Awal baris setiap offset, untuk memetakan posisi ke nomor baris.
      final lineStarts = <int>[0];
      for (var i = 0; i < source.length; i++) {
        if (source[i] == '\n') lineStarts.add(i + 1);
      }

      for (final match in _errorInterpolation.allMatches(source)) {
        final offset = match.start;
        var low = 0;
        var high = lineStarts.length - 1;
        while (low < high) {
          final mid = (low + high + 1) ~/ 2;
          if (lineStarts[mid] <= offset) {
            low = mid;
          } else {
            high = mid - 1;
          }
        }
        final line = lines[low];
        // `(e) => e.toString()` memetakan elemen daftar JSON, bukan galat.
        if (RegExp(r'\((e|err|error)\)\s*=>').hasMatch(line)) continue;
        sites.add(_Site(path, low + 1, line, calls[offset]));
      }
    }

    final uiSites = sites.where((site) => !site.isLogOnly).toList();
    final logSites = sites.where((site) => site.isLogOnly).toList();

    final unexpected = uiSites
        .where((site) => !_allowed.containsKey(site.key))
        .toList();

    expect(
      unexpected,
      isEmpty,
      reason:
          'Galat mentah bisa sampai ke pengguna tanpa dipetakan. '
          'Pakai userMessage(...) dari lib/utils/app_error_message.dart, '
          'atau tambahkan ke daftar pengecualian beserta alasannya.\n'
          '${unexpected.join('\n')}',
    );

    for (final entry in _allowed.entries) {
      expect(
        entry.value.trim(),
        isNotEmpty,
        reason: 'pengecualian ${entry.key} tidak punya alasan',
      );
    }

    // Jumlah situs yang dipetakan dilaporkan dari sini, bukan dari hitungan
    // manual. Bila angka ini berubah, test gagal dan pemanggilnya wajib
    // menjelaskan situs baru atau yang hilang.
    expect(
      uiSites.length,
      _allowed.length,
      reason:
          'jumlah situs galat mentah yang bukan log berubah: '
          '${uiSites.length}. Situs: ${uiSites.join(', ')}',
    );
    expect(
      logSites,
      isNotEmpty,
      reason: 'tidak ada satu pun situs log yang terbaca, penelusuran rusak',
    );
  });
}
