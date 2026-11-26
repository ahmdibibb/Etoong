import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _dartSources() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

void main() {
  test('rute lama kasir tidak dirujuk di aplikasi', () {
    final paths = _dartSources()
        .where((file) => file.readAsStringSync().contains('/cash-shift'))
        .map((file) => file.path);
    expect(paths, isEmpty);
  });

  test('teks aplikasi dan ekspor tidak menyebut istilah lama kasir', () {
    final quoted = RegExp(
      r'''(?:'([^'\\]*(?:\\.[^'\\]*)*)'|"([^"\\]*(?:\\.[^"\\]*)*)")''',
    );
    final word = RegExp(
      r'(^|[^a-z0-9_.\\-])shift(?=$|[^a-z0-9_.\\-])',
      caseSensitive: false,
    );
    final interpolation = RegExp(r'\$\{[^}]*\}|\$[a-zA-Z_]\w*');
    final matches = <String>[];
    for (final file in _dartSources()) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        for (final match in quoted.allMatches(
          line.replaceAll(interpolation, ''),
        )) {
          final text = match.group(1) ?? match.group(2)!;
          if (text == 'shift' &&
              file.path.endsWith('shift_close_report.dart')) {
            continue; // Kunci JSON laporan dari server.
          }
          if (word.hasMatch(text)) matches.add('${file.path}:${i + 1}: $text');
        }
      }
    }
    expect(matches, isEmpty);
  });
}
