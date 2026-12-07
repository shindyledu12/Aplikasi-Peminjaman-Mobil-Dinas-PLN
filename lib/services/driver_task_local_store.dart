import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/lingkungan.dart';

/// Penyimpanan sementara progres Driver di perangkat.
///
/// Dipakai hanya sebagai cadangan ketika backend belum mendukung aksi Driver
/// (endpoint `alur_driver.php` belum ada di server). Dengan begitu alur
/// Driver tetap bisa dijalankan dan dicoba, tanpa pernah menampilkan data
/// milik driver yang salah.
///
/// Data di sini **bukan** sumber kebenaran. Begitu backend tersedia, data
/// diambil dari server dan penyimpanan lokal ini diabaikan.
class DriverTaskLocalStore {
  DriverTaskLocalStore._();

  static const String _kunci = 'alur_driver_lokal';

  /// Untuk widget test: kalau diisi, dipakai menggantikan `SharedPreferences`.
  static DriverTaskLocalPalsu? untukTest;

  /// Membaca seluruh progres tersimpan.
  static Future<Map<String, dynamic>> baca() async {
    final DriverTaskLocalPalsu? palsu = untukTest;
    if (palsu != null) {
      return palsu.isi;
    }

    if (dalamWidgetTest) {
      return <String, dynamic>{};
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? teks = prefs.getString(_kunci);
      if (teks == null || teks.isEmpty) {
        return <String, dynamic>{};
      }
      final dynamic hasil = jsonDecode(teks);
      return hasil is Map<String, dynamic> ? hasil : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// Menyimpan progres satu penugasan.
  static Future<void> simpan(
    String kdPeminjaman,
    Map<String, dynamic> data,
  ) async {
    final DriverTaskLocalPalsu? palsu = untukTest;
    if (palsu != null) {
      palsu.isi[kdPeminjaman] = data;
      return;
    }

    if (dalamWidgetTest) {
      return;
    }

    try {
      final Map<String, dynamic> semua = await baca();
      semua[kdPeminjaman] = data;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci, jsonEncode(semua));
    } catch (_) {
      // Penyimpanan tidak tersedia; progres tetap di memori saja.
    }
  }

  /// Menghapus progres satu penugasan.
  static Future<void> hapus(String kdPeminjaman) async {
    final DriverTaskLocalPalsu? palsu = untukTest;
    if (palsu != null) {
      palsu.isi.remove(kdPeminjaman);
      return;
    }

    if (dalamWidgetTest) {
      return;
    }

    try {
      final Map<String, dynamic> semua = await baca();
      semua.remove(kdPeminjaman);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci, jsonEncode(semua));
    } catch (_) {
      // Penyimpanan tidak tersedia.
    }
  }

  /// Menghapus seluruh progres lokal.
  static Future<void> hapusSemua() async {
    final DriverTaskLocalPalsu? palsu = untukTest;
    if (palsu != null) {
      palsu.isi.clear();
      return;
    }

    if (dalamWidgetTest) {
      return;
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kunci);
    } catch (_) {
      // Penyimpanan tidak tersedia.
    }
  }
}

/// Penyimpanan palsu untuk widget test.
class DriverTaskLocalPalsu {
  Map<String, dynamic> isi = <String, dynamic>{};
}
