import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/vehicle.dart';
import '../utils/api_config.dart';

/// Menampilkan foto kendaraan dari perangkat, dari server, atau dari assets.
///
/// Dibuat sebagai satu komponen supaya semua tempat yang menampilkan foto
/// kendaraan (daftar, form, dan kartu peminjaman) konsisten dan tidak salah
/// memakai [Image.asset] untuk file hasil unggahan.
///
/// Komponen ini juga satu-satunya pintu masuk foto kendaraan, jadi di sinilah
/// [Image.file] dijaga supaya tidak pernah dipanggil di web — widget itu
/// membuat seluruh halaman merah di Chrome.
class VehiclePhoto extends StatelessWidget {
  const VehiclePhoto({
    super.key,
    required this.vehicle,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.fallbackIcon = Icons.directions_car,
    this.backgroundColor,
    this.borderRadius,
  });

  final Vehicle vehicle;
  final BoxFit fit;
  final double? width;
  final double? height;
  final IconData fallbackIcon;

  /// Latar di belakang foto.
  ///
  /// Foto kendaraan bawaan (`mobil.png`, `motor.jpeg`) berlatar putih, jadi
  /// kalau diletakkan di atas kartu putih mobilnya nyaris tak terlihat dan
  /// terlihat seperti foto hilang. Memberi latar tipis membuat siluet mobil
  /// tetap terbaca.
  final Color? backgroundColor;

  /// Sudut untuk latar, dipakai bersama [backgroundColor].
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final image = _gambar();

    final content = SizedBox(
      width: width,
      height: height,
      child: Padding(padding: const EdgeInsets.all(4), child: image),
    );

    final background = backgroundColor;
    if (background == null) {
      return content;
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: background,
        borderRadius: borderRadius ?? BorderRadius.circular(8),
      ),
      child: content,
    );
  }

  /// Memilih sumber gambar sesuai isi [Vehicle.photoPath].
  ///
  /// Nilai di [Vehicle.photoPath] bisa berasal dari tiga tempat dengan
  /// bentuk yang berbeda:
  ///
  /// * berkas lokal di perangkat (hasil memilih foto lewat galeri/kamera di
  ///   aplikasi asli) — hanya bisa dibuka `Image.file`, yang di web membuat
  ///   seluruh halaman merah, jadi di web berkas lokal dilewatkan;
  /// * jalur relatif di server dari kolom `dt_kendaraan.foto` (misalnya
  ///   `asset/images/kendaraan/x.jpg`) — diubah jadi URL penuh;
  /// * URL penuh — dipakai apa adanya.
  ///
  /// Berkas yang tidak bisa dimuat selalu jatuh ke ikon [_fallback], tidak
  /// pernah membuat layar merah.
  Widget _gambar() {
    final String path = vehicle.photoPath?.trim() ?? '';
    if (path.isEmpty) {
      return _asset();
    }

    if (_isUrl(path)) {
      return _network(path);
    }

    if (!kIsWeb && _isBerkasLokal(path)) {
      return Image.file(
        File(path),
        fit: fit,
        errorBuilder: (context, _, _) => _fallback(),
      );
    }

    return _network(ApiConfig.urlFotoKendaraan(path));
  }

  Widget _asset() => Image.asset(
    vehicle.imageAsset,
    fit: fit,
    filterQuality: FilterQuality.high,
    errorBuilder: (context, _, _) => _fallback(),
  );

  Widget _network(String url) => Image.network(
    url,
    fit: fit,
    errorBuilder: (context, _, _) => _asset(),
  );

  /// True kalau [path] sudah berupa alamat jaringan.
  static bool _isUrl(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  /// True kalau [path] menunjuk berkas di perangkat, bukan milik server.
  ///
  /// Berkas aplikasi selalu berupa jalur absolut (`/data/user/0/...`,
  /// `C:\Users\...`) atau URL `file:`, sedangkan nilai dari database
  /// tidak pernah berbentuk begitu.
  static bool _isBerkasLokal(String path) =>
      path.startsWith('/') ||
      path.startsWith('file:') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);

  Widget _fallback() =>
      Icon(fallbackIcon, size: 26, color: const Color(0xFFB4BCC4));
}
