import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Penanda "generasi akun".
///
/// Nilainya naik setiap kali pengguna login, mendaftar, atau logout. Provider
/// yang menyimpan data milik akun cukup menulis `ref.watch(authEpochProvider)`
/// di awal `build()`-nya — Riverpod otomatis membuang cache dan mengambil
/// ulang data untuk akun yang baru.
///
/// Ini menggantikan daftar `ref.invalidate(...)` manual di `AuthNotifier`
/// yang mudah tertinggal: daftar manual hanya berisi provider yang diingat
/// penulisnya, sedangkan watch pada epoch berlaku untuk semua provider yang
/// mendaftar — termasuk provider baru, tanpa sentuhan tambahan.
class AuthEpochNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Naikkan generasi akun sehingga seluruh provider data dimuat ulang.
  void bump() => state = state + 1;
}

final authEpochProvider = NotifierProvider<AuthEpochNotifier, int>(
  AuthEpochNotifier.new,
);