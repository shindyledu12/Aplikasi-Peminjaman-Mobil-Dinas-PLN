import 'package:flutter/material.dart';

import '../models/titik_lokasi.dart';
import '../utils/lingkungan.dart';
import 'peta_dasar.dart';
import 'route_map_placeholder.dart';

/// Peta rute dengan kendaraan yang bergerak, dipakai pada halaman Detail
/// Perjalanan dan kartu Antrean Saya supaya tampilannya menyerupai peta
/// navigasi: jalan dan bangunan asli (ubin OpenStreetMap) di bawah garis
/// rute biru, dengan penanda asal/ tujuan dan ikon kendaraan yang jalan.
///
/// Pergerakannya murni animasi di dalam aplikasi karena project ini belum
/// terhubung GPS; yang dicatat di database tetap waktu mulai dan kilometer.
class RouteMapLive extends StatefulWidget {
  const RouteMapLive({
    super.key,
    this.height = 170,
    this.onProgress,
    this.pusat,
    this.zoom = 15,
  });

  final double height;

  /// Dipanggil tiap posisi kendaraan berubah; dipakai halaman Detail
  /// Perjalanan untuk memperbarui jarak tempuh yang tampil.
  final ValueChanged<double>? onProgress;

  /// Titik tengah peta; null berarti memakai kawasan kantor
  /// ([TitikLokasi.lokasiAwal]) sebagai titik berangkat yang wajar.
  ///
  /// Begitu backend menyimpan koordinat tujuan, halaman pemanggil bisa
  /// langsung melempar titik itu ke sini tanpa mengubah widget ini.
  final TitikLokasi? pusat;

  /// Skala peta; 15 kira-kira skala jalan lingkungan seperti navigasi.
  final int zoom;

  /// Memaksa animasi menyala atau mati; null berarti menyesuaikan
  /// lingkungan.
  ///
  /// Widget test mematikan animasi secara otomatis karena `pumpAndSettle`
  /// tidak akan pernah selesai selama ada animasi berulang.
  static bool? paksaAnimasi;

  /// True kalau animasi boleh jalan pada lingkungan yang sedang dipakai.
  static bool get animasiDiizinkan => paksaAnimasi ?? !dalamWidgetTest;

  @override
  State<RouteMapLive> createState() => _RouteMapLiveState();
}

class _RouteMapLiveState extends State<RouteMapLive>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontroler;

  @override
  void initState() {
    super.initState();

    _kontroler = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );

    if (RouteMapLive.animasiDiizinkan) {
      _kontroler
        ..addListener(_umumkan)
        ..repeat();
    }

    // Posisi awal tetap dilaporkan supaya halaman pemanggil langsung punya
    // nilai jarak, walau animasinya tidak berjalan.
    WidgetsBinding.instance.addPostFrameCallback((_) => _umumkan());
  }

  void _umumkan() {
    if (!mounted) {
      return;
    }
    widget.onProgress?.call(_kontroler.value);
  }

  @override
  void dispose() {
    _kontroler.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Peta sungguhan sebagai latar; kalau ubin belum sampai atau
            // gagal dimuat, latar polosnya tetap terbaca seperti sebelumnya.
            PetaDasar(
              pusat: widget.pusat ?? TitikLokasi.lokasiAwal,
              zoom: widget.zoom,
            ),

            // Garis rute, penanda asal/ tujuan, dan kendaraan yang bergerak
            // dipasang di atas peta — posisinya tetap mengikuti ukuran kartu.
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _kontroler,
                builder: (context, child) => CustomPaint(
                  painter: RouteMapPainter(posisi: _kontroler.value),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
