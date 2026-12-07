import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/lingkungan.dart';

/// Penyimpanan sesi login aktif (user biasa maupun Admin) supaya reload atau
/// tab baru tidak langsung mengeluarkan pengguna.
///
/// Aplikasi dulu hanya menyimpan sesi di memori, jadi setiap kali halaman di-
/// reload pengguna selalu kembali ke layar onboarding walau belum menekan
/// tombol "Keluar". Sekarang sesi disimpan memakai `shared_preferences`
/// (localStorage pada versi web) dan hanya dihapus oleh `signOut()`, sehingga
/// reload, menutup tab, maupun membuka ulang aplikasi tetap masuk sebagai akun
/// yang sama.
///
/// Hanya ada satu sesi aktif: akun terakhir yang login (user atau Admin),
/// disimpan di satu kunci dengan penanda `tipe`.
class SesiLoginStore {
  SesiLoginStore._();

  static const String _kunci = 'sesi_login_aktif';

  /// Untuk widget test: kalau diisi, dipakai menggantikan `SharedPreferences`
  /// karena plugin penyimpanan tidak terpasang di widget test.
  static SesiLoginPalsu? untukTest;

  /// Simpan sesi yang sedang aktif; dipanggil begitu login berhasil.
  static Future<void> simpan(Map<String, dynamic> isi) async {
    final SesiLoginPalsu? palsu = untukTest;
    if (palsu != null) {
      palsu.isi = isi;
      return;
    }

    if (dalamWidgetTest) {
      // Plugin penyimpanan tidak ada di widget test; sesi cukup di memori.
      return;
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kunci, jsonEncode(isi));
    } catch (_) {
      // Penyimpanan tidak tersedia; sesi tetap di memori saja.
    }
  }

  /// Baca sesi tersimpan; `null` kalau belum pernah login atau gagal dibaca.
  static Future<Map<String, dynamic>?> baca() async {
    final SesiLoginPalsu? palsu = untukTest;
    if (palsu != null) {
      return palsu.isi;
    }

    if (dalamWidgetTest) {
      return null;
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? teks = prefs.getString(_kunci);
      if (teks == null || teks.isEmpty) {
        return null;
      }

      final dynamic hasil = jsonDecode(teks);
      return hasil is Map<String, dynamic> ? hasil : null;
    } catch (_) {
      return null;
    }
  }

  /// Hapus sesi; dipanggil `signOut()` pada tombol "Keluar".
  static Future<void> hapus() async {
    final SesiLoginPalsu? palsu = untukTest;
    if (palsu != null) {
      palsu.isi = null;
      return;
    }

    if (dalamWidgetTest) {
      return;
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kunci);
    } catch (_) {
      // Penyimpanan tidak tersedia; sesi sudah dihapus dari memori.
    }
  }
}

/// Penyimpanan sesi palsu untuk widget test.
///
/// Plugin `shared_preferences` tidak terpasang di widget test, jadi test
/// mengisi field ini untuk menguji alur simpan–baca–hapus tanpa menyentuh
/// penyimpanan asli. Setel `SesiLoginStore.untukTest = null` di `tearDown`
/// supaya sesi tidak bocor ke test berikutnya.
class SesiLoginPalsu {
  /// Isi sesi terakhir; `null` berarti tidak sedang login.
  Map<String, dynamic>? isi;
}
