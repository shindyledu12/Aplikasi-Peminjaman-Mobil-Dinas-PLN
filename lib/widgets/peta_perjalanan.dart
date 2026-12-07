import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/pelacakan_perjalanan.dart';
import '../models/titik_lokasi.dart';
import '../services/rute_service.dart';
import '../utils/constants.dart';

/// Widget peta perjalanan bersama untuk Driver dan User.
///
/// Menampilkan:
///   - marker titik jemput (biru) dan tujuan (merah),
///   - polyline rute jalan hasil OSRM (abu-abu tebal) — mengikuti jalan,
///     bukan garis lurus,
///   - polyline jejak GPS aktual (biru muda) kalau ada beberapa titik,
///   - marker posisi kendaraan terkini (kuning) selama perjalanan berjalan.
///
/// Kalau layanan rute gagal, TIDAK digambar garis lurus palsu; cukup
/// marker dan (kalau ada) jejak GPS, plus pesan singkat di bawah peta.
///
/// Atribusi OpenStreetMap selalu tampil (syarat lisensi ODbL).
class PetaPerjalanan extends StatefulWidget {
  const PetaPerjalanan({
    super.key,
    required this.pelacakan,
    this.jejak = const <TitikLokasi>[],
    this.tinggi = 220,
    this.ruteService,
  });

  /// Hasil pelacakan terbaru dari backend.
  final PelacakanPerjalanan pelacakan;

  /// Jejak GPS aktual yang sudah dikumpulkan halaman pemantau (opsional).
  final List<TitikLokasi> jejak;

  final double tinggi;

  /// Bisa disuntik untuk pengujian.
  final RuteService? ruteService;

  @override
  State<PetaPerjalanan> createState() => _PetaPerjalananState();
}

class _PetaPerjalananState extends State<PetaPerjalanan> {
  final MapController _peta = MapController();

  /// Rute jalan yang sedang/b sudah dimuat (cache per judul).
  List<TitikLokasi> _rute = [];
  bool _memuatRute = false;
  String? _pesanRute;

  @override
  void initState() {
    super.initState();
    _muatRute();
  }

  @override
  void didUpdateWidget(PetaPerjalanan lama) {
    super.didUpdateWidget(lama);
    // Rute hanya diminta ulang kalau titik ujungnya berubah — bukan tiap
    // posisi kendaraan bergerak.
    if (lama.pelacakan.jemput != widget.pelacakan.jemput ||
        lama.pelacakan.tujuanTitik != widget.pelacakan.tujuanTitik) {
      _rute = [];
      _pesanRute = null;
      _muatRute();
    }
  }

  Future<void> _muatRute() async {
    final TitikLokasi? asal = widget.pelacakan.jemput;
    final TitikLokasi? tujuan = widget.pelacakan.tujuanTitik;
    if (asal == null || tujuan == null) {
      // Tanpa pasangan titik lengkap tidak ada yang bisa dirutekan.
      return;
    }

    setState(() {
      _memuatRute = true;
      _pesanRute = null;
    });

    final HasilRute hasil =
        await (widget.ruteService ?? RuteService()).ambil(asal, tujuan);

    if (!mounted) {
      return;
    }

    setState(() {
      _memuatRute = false;
      if (hasil.sukses) {
        _rute = hasil.jalur;
        _pesanRute = null;
      } else {
        // Gagal: jangan gambar garis lurus — cukup pesan.
        _rute = [];
        _pesanRute = hasil.pesan ?? 'Rute jalan tidak tersedia.';
      }
    });
  }

  LatLng? _keLatLng(TitikLokasi? t) =>
      t == null ? null : LatLng(t.lat, t.lng);

  List<LatLng> _keLatLngList(List<TitikLokasi> titik) =>
      titik.map((TitikLokasi t) => LatLng(t.lat, t.lng)).toList();

  @override
  Widget build(BuildContext context) {
    final PelacakanPerjalanan p = widget.pelacakan;
    final TitikLokasi? jemput = p.jemput;
    final TitikLokasi? tujuan = p.tujuanTitik;
    final TitikLokasi? posisi = p.posisiKendaraan;

    final List<Marker> markers = <Marker>[];
    if (jemput != null) {
      markers.add(
        Marker(
          point: LatLng(jemput.lat, jemput.lng),
          width: 34,
          height: 34,
          child: const _IkonTitik(
            warna: Color(0xFF1565C0),
            ikon: Icons.play_arrow_rounded,
          ),
        ),
      );
    }
    if (tujuan != null) {
      markers.add(
        Marker(
          point: LatLng(tujuan.lat, tujuan.lng),
          width: 34,
          height: 34,
          child: const _IkonTitik(
            warna: Color(0xFFC62828),
            ikon: Icons.flag_rounded,
          ),
        ),
      );
    }
    if (posisi != null && p.sedangBerjalan) {
      markers.add(
        Marker(
          point: LatLng(posisi.lat, posisi.lng),
          width: 42,
          height: 42,
          child: const _IkonTitik(
            warna: Color(0xFFF9A825),
            ikon: Icons.directions_car_rounded,
            putih: true,
          ),
        ),
      );
    }

    // Jejak GPS aktual hanya digambar kalau ada lebih dari satu titik;
    // satu titik tunggal tidak membentuk jalur.
    final List<Polyline> polylines = <Polyline>[];
    if (_rute.isNotEmpty) {
      polylines.add(
        Polyline(
          points: _keLatLngList(_rute),
          strokeWidth: 5,
          color: const Color(0xFF78909C),
        ),
      );
    }
    if (widget.jejak.length > 1) {
      polylines.add(
        Polyline(
          points: _keLatLngList(widget.jejak),
          strokeWidth: 3,
          color: const Color(0xFF42A5F5),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: SizedBox(
            height: widget.tinggi,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _peta,
                  options: MapOptions(
                    initialCenter: _keLatLng(p.titikFokus) ??
                        const LatLng(-6.9932, 110.4168),
                    initialZoom: 13,
                    minZoom: 3,
                    maxZoom: 18,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'pln.mobile.pelacakan',
                      maxNativeZoom: 19,
                    ),
                    PolylineLayer(polylines: polylines),
                    MarkerLayer(markers: markers),
                    const RichAttributionWidget(
                      alignment: AttributionAlignment.bottomRight,
                      attributions: <TextSourceAttribution>[
                        TextSourceAttribution(
                          '© OpenStreetMap contributors',
                          onTap: null,
                        ),
                      ],
                    ),
                  ],
                ),
                if (_memuatRute)
                  const Positioned(
                    top: 8,
                    left: 8,
                    child: _LencanaRute(
                      teks: 'Memuat rute jalan…',
                      ikon: Icons.route_rounded,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_pesanRute != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _pesanRute!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _peta.dispose();
    super.dispose();
  }
}

/// Marker bundar berikon untuk jemput/tujuan/kendaraan.
class _IkonTitik extends StatelessWidget {
  const _IkonTitik({
    required this.warna,
    required this.ikon,
    this.putih = false,
  });

  final Color warna;
  final IconData ikon;
  final bool putih;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: warna,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: Icon(ikon, color: putih ? Colors.white : Colors.white, size: 20),
    );
  }
}

/// Label kecil di sudut peta.
class _LencanaRute extends StatelessWidget {
  const _LencanaRute({required this.teks, required this.ikon});

  final String teks;
  final IconData ikon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AppRadius.small),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 3),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            teks,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textStrong,
            ),
          ),
        ],
      ),
    );
  }
}
