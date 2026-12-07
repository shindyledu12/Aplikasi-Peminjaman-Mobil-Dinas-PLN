import 'dart:math' as math;

import '../models/titik_lokasi.dart';

/// Perhitungan jarak di permukaan bumi.
///
/// Dipakai untuk memperkirakan jarak tempuh dari "Lokasi Jemput" ke
/// "Tujuan" yang dipilih User saat mengajukan peminjaman. Perkiraannya
/// dipakai sebagai panduan bagi Driver saat mengisi pengajuan pengisian, jadi
/// tidak perlu presisi seperti odometer.
///
/// Rumus yang dipakai adalah rumus haversine: bola bumi dianggap berbentuk
/// bola sempurna dengan jari-jari 6.371 km.
class Jarak {
  const Jarak._();

  /// Jari-jari bumi dalam kilometer.
  static const double jariJariBumiKm = 6371.0;

  /// Jarak antara dua titik dalam kilometer.
  ///
  /// Mengembalikan null kalau salah satu titiknya tidak ada atau koordinatnya
  /// tidak valid.
  static double? antara(TitikLokasi? asal, TitikLokasi? tujuan) {
    if (asal == null || tujuan == null) {
      return null;
    }
    if (!_valid(asal) || !_valid(tujuan)) {
      return null;
    }

    final double dLat = _rad(tujuan.lat - asal.lat);
    final double dLng = _rad(tujuan.lng - asal.lng);

    final double lat1 = _rad(asal.lat);
    final double lat2 = _rad(tujuan.lat);

    final double a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);

    // `a` dibatasi supaya tidak keluar dari 1 karena pembulatan floating point.
    final double nilai = a.clamp(0.0, 1.0);
    final double sudut = 2 * math.atan2(math.sqrt(nilai), math.sqrt(1 - nilai));

    return jariJariBumiKm * sudut;
  }

  /// Jarak dalam bentuk teks siap tampil, mis. "45,3 km".
  ///
  /// Null kalau jaraknya belum diketahui.
  static String? label(double? kilometer) {
    if (kilometer == null) {
      return null;
    }
    if (kilometer < 1) {
      // Jarak terlalu dekat untuk ditulis dengan satuan kilometer.
      return '${(kilometer * 1000).round()} m';
    }
    return '${kilometer.toStringAsFixed(1)} km';
  }

  static bool _valid(TitikLokasi titik) =>
      titik.lat >= -90 &&
      titik.lat <= 90 &&
      titik.lng >= -180 &&
      titik.lng <= 180;

  static double _rad(double derajat) => derajat * math.pi / 180;
}
