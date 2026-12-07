import 'dart:async';

import 'package:flutter/material.dart';

import '../models/pelacakan_perjalanan.dart';
import '../services/api_trip_tracking_service.dart';
import '../services/data_result.dart';
import '../services/rute_service.dart';
import '../state/auth_state.dart';
import '../utils/constants.dart';
import '../utils/pelacakan_konfig.dart';
import 'peta_perjalanan.dart';
import 'route_map_placeholder.dart';

/// Peta pelacakan yang memantau posisi kendaraan sendiri.
///
/// Dipakai tiga tempat dengan satu kode yang sama:
///
/// * halaman perjalanan Driver (dengan [kdDriver]),
/// * halaman Detail Perjalanan User,
/// * kartu "Dalam Perjalanan" di Antrean Saya.
///
/// Perilaku:
/// - memuat data dari `pelacakan.php` begitu tampil, lalu memuat ulang tiap
///   [PelacakanKonfig.intervalPantau] selama perjalanan belum selesai —
///   polling berhenti otomatis begitu statusnya SELESAI, jadi tidak ada
///   permintaan terus-menerus setelah perjalanan tutup;
/// - kalau server gagal dihubungi, data terakhir yang tampil dipertahankan
///   dan baris "koneksi terputus" muncul — bukan layar kosong;
/// - baris info menampilkan umur posisi ("10 detik lalu") dan menandai
///   posisi yang sudah basi, sesuai waktu pencatatan server;
/// - di dalam widget test peta diganti peta statis dan tidak ada request
///   jaringan maupun timer (pola yang sama dengan `RouteMapLive`).
class PetaPemantau extends StatefulWidget {
  const PetaPemantau({
    super.key,
    required this.kdPeminjaman,
    this.kdUser,
    this.kdDriver,
    this.height = 200,
    this.service,
    this.ruteService,
    this.tampilkanInfo = true,
    this.petaBuilder,
  });

  /// Nomor peminjaman yang dipantau.
  final String kdPeminjaman;

  /// Pemilik peminjaman; null berarti diambil dari sesi login.
  final String? kdUser;

  /// Driver yang ditugaskan; diisi halaman Driver supaya membaca posisinya
  /// sendiri lewat jalur yang sama dengan User.
  final String? kdDriver;

  /// Tinggi kotak peta.
  final double height;

  /// Bisa disuntik untuk pengujian; null berarti memakai API sungguhan.
  final TripTrackingService? service;

  /// Bisa disuntik untuk pengujian rute OSRM.
  final RuteService? ruteService;

  /// Baris status/posisi di bawah peta; dimatikan halaman yang sudah
  /// menampilkan keterangan rute sendiri.
  final bool tampilkanInfo;

  /// Bisa disuntik untuk pengujian: mengganti widget peta (flutter_map)
  /// dengan widget ringan tanpa jaringan.
  final Widget Function(PelacakanPerjalanan pelacakan, double height)?
  petaBuilder;

  @override
  State<PetaPemantau> createState() => _PetaPemantauState();
}

class _PetaPemantauState extends State<PetaPemantau> {
  TripTrackingService? _serviceCache;

  /// Kode pemilik yang dipakai membaca pelacakan (dari widget atau sesi).
  String? _kdUser;

  /// Supaya pemuatan hanya sekali walau dependensi berubah berkali-kali.
  bool _sudahMulai = false;

  PelacakanPerjalanan? _data;
  String? _galat;
  bool _memuat = true;

  /// Timer pemantauan; hanya berjalan selama perjalanan belum selesai.
  Timer? _pantau;

  TripTrackingService _service() =>
      widget.service ?? (_serviceCache ??= ApiTripTrackingService.create());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMulai) {
      return;
    }
    _sudahMulai = true;
    _kdUser = widget.kdUser ?? AuthStateScope.maybeOf(context)?.kdUser;

    // Di widget test (tanpa paksaPeta) tidak ada request maupun timer;
    // cukup peta statis seperti widget peta lama.
    if (!PelacakanKonfig.petaDiizinkan) {
      _memuat = false;
      return;
    }
    if (widget.kdPeminjaman.isEmpty) {
      _memuat = false;
      _galat = 'Nomor peminjaman tidak tersedia.';
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _muat();
      }
    });
  }

  @override
  void didUpdateWidget(PetaPemantau lama) {
    super.didUpdateWidget(lama);

    // Peminjamannya berganti (kartu yang sama dipakai ulang): mulai dari
    // awal, termasuk membatalkan timer lama.
    if (lama.kdPeminjaman != widget.kdPeminjaman) {
      _pantau?.cancel();
      _pantau = null;
      _data = null;
      _galat = null;
      _memuat = true;
      if (PelacakanKonfig.petaDiizinkan && widget.kdPeminjaman.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _muat();
          }
        });
      }
    }
  }

  Future<void> _muat() async {
    final DataResult<PelacakanPerjalanan> hasil = await _service()
        .muatPelacakan(
          kdPeminjaman: widget.kdPeminjaman,
          kdUser: _kdUser,
          kdDriver: widget.kdDriver,
        );

    if (!mounted) {
      return;
    }

    setState(() {
      _memuat = false;
      if (hasil.isSuccess && hasil.data != null) {
        // Data lama sengaja tidak dibersihkan: kalau permintaan berikutnya
        // gagal (koneksi putus), posisi terakhir yang pernah berhasil
        // tetap tampil.
        _data = hasil.data;
        _galat = null;
      } else {
        _galat = hasil.errorMessage ?? 'Gagal memuat pelacakan perjalanan.';
      }
    });

    _aturPantau();
  }

  void _aturPantau() {
    if (!PelacakanKonfig.petaDiizinkan) {
      return;
    }

    // Polling berjalan selama perjalanan belum selesai. Kalau belum pernah
    // berangkat, pemantauan tetap menyala supaya user langsung melihat
    // kendaraan bergerak begitu driver memulai perjalanan.
    final bool layak =
        _data == null || _data!.statusPerjalanan != StatusPerjalananPeta.selesai;

    if (layak && _pantau == null) {
      _pantau = Timer.periodic(PelacakanKonfig.intervalPantau, (_) {
        if (mounted) {
          _muat();
        }
      });
    } else if (!layak && _pantau != null) {
      _pantau!.cancel();
      _pantau = null;
    }
  }

  @override
  void dispose() {
    _pantau?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Lingkungan tanpa jaringan (widget test): peta statis tanpa request,
    // timer, maupun baris tambahan — persis tinggi widget peta lama.
    if (!PelacakanKonfig.petaDiizinkan) {
      return RouteMapPlaceholder(height: widget.height);
    }

    final PelacakanPerjalanan? data = _data;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (data == null)
          _AreaKosong(
            height: widget.height,
            memuat: _memuat,
            galat: _galat,
            onUlang: () {
              setState(() {
                _memuat = true;
                _galat = null;
              });
              _muat();
            },
          )
        else
          widget.petaBuilder?.call(data, widget.height) ??
              PetaPerjalanan(
                pelacakan: data,
                tinggi: widget.height,
                ruteService: widget.ruteService,
              ),
        if (widget.tampilkanInfo && data != null)
          _BarisInfo(pelacakan: data, koneksiGagal: _galat != null),
      ],
    );
  }
}

/// Kotak peta sebelum data pertama berhasil dimuat.
class _AreaKosong extends StatelessWidget {
  const _AreaKosong({
    required this.height,
    required this.memuat,
    required this.galat,
    required this.onUlang,
  });

  final double height;
  final bool memuat;
  final String? galat;
  final VoidCallback onUlang;

  @override
  Widget build(BuildContext context) {
    if (galat != null) {
      return Container(
        height: height,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F3F4),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.cloud_off_rounded,
              size: 22,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 6),
            Text(
              galat!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onUlang,
              icon: const Icon(Icons.refresh_rounded, size: 14),
              label: const Text('Coba lagi'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.borderBlue),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                textStyle: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE5E9E8),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: memuat
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            )
          : const Text(
              'Peta perjalanan tidak tersedia.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 9.5),
            ),
    );
  }
}

/// Baris keterangan di bawah peta: status perjalanan, posisi kendaraan
/// beserta umurnya, jam berangkat/kembali, dan peringatan koneksi.
class _BarisInfo extends StatelessWidget {
  const _BarisInfo({required this.pelacakan, required this.koneksiGagal});

  final PelacakanPerjalanan pelacakan;
  final bool koneksiGagal;

  static String _jam(DateTime? waktu) {
    if (waktu == null) {
      return '-';
    }
    return '${waktu.hour.toString().padLeft(2, '0')}:'
        '${waktu.minute.toString().padLeft(2, '0')}';
  }

  static String _umur(double detik) {
    if (detik < 60) {
      return '${detik.round()} detik lalu';
    }
    final int menit = (detik / 60).floor();
    if (menit < 60) {
      return '$menit menit lalu';
    }
    return '${(menit / 60).floor()} jam lalu';
  }

  @override
  Widget build(BuildContext context) {
    final PelacakanPerjalanan p = pelacakan;

    final String statusLabel;
    final Color statusWarna;
    switch (p.statusPerjalanan) {
      case StatusPerjalananPeta.berangkat:
        statusLabel = 'Perjalanan berlangsung';
        statusWarna = const Color(0xFF1E9B3B);
      case StatusPerjalananPeta.selesai:
        statusLabel = 'Perjalanan selesai';
        statusWarna = AppColors.textMuted;
      case StatusPerjalananPeta.belumMulai:
        statusLabel = 'Menunggu Driver memulai perjalanan';
        statusWarna = const Color(0xFF9A6A00);
    }

    // Baris posisi: umur data posisi dipakai membedakan posisi segar,
    // posisi yang mungkin sudah tidak aktual, dan kendaraan yang belum
    // pernah mengirim lokasi.
    final String posisiTeks;
    final Color posisiWarna;
    final double? umur = p.umurPosisiDetik();
    final bool basi = p.posisiBasi(
      batasDetik: PelacakanKonfig.ambangBasiDetik,
    );

    if (p.posisiKendaraan == null) {
      if (p.sudahSelesai) {
        posisiTeks = 'Kendaraan tidak mengirim lokasi selama perjalanan.';
        posisiWarna = AppColors.textSubtle;
      } else if (p.statusPerjalanan == StatusPerjalananPeta.belumMulai) {
        posisiTeks = 'Kendaraan belum berangkat.';
        posisiWarna = AppColors.textSubtle;
      } else {
        posisiTeks = 'Menunggu posisi GPS dari Driver.';
        posisiWarna = const Color(0xFF9A6A00);
      }
    } else {
      final String jam = _jam(p.posisiDiperbarui);
      if (p.sudahSelesai) {
        posisiTeks = 'Posisi terakhir kendaraan: $jam';
        posisiWarna = AppColors.textStrong;
      } else {
        posisiTeks = 'Posisi kendaraan: $jam'
            '${umur == null ? '' : ' • ${_umur(umur)}'}'
            '${basi ? ' • mungkin sudah tidak aktual' : ''}';
        posisiWarna = basi ? const Color(0xFFB02A37) : AppColors.textStrong;
      }
    }

    final List<Widget> anak = <Widget>[
      Row(
        children: <Widget>[
          Icon(Icons.circle, size: 7, color: statusWarna),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              statusLabel,
              style: TextStyle(
                color: statusWarna,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      Text(
        posisiTeks,
        style: TextStyle(color: posisiWarna, fontSize: 9, height: 1.3),
      ),
    ];

    // Jam berangkat/kembali dari server, kalau sudah tercatat.
    final String berangkat = p.jamBerangkat ?? '';
    final String kembali = p.jamKembali ?? '';
    if (berangkat.isNotEmpty || kembali.isNotEmpty) {
      anak.add(
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            [
              if (berangkat.isNotEmpty) 'Berangkat $berangkat',
              if (kembali.isNotEmpty) 'Kembali $kembali',
            ].join(' • '),
            style: const TextStyle(
              color: AppColors.textSubtle,
              fontSize: 8.5,
            ),
          ),
        ),
      );
    }

    if (koneksiGagal) {
      anak.add(
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Row(
            children: <Widget>[
              Icon(Icons.wifi_off_rounded, size: 11, color: Color(0xFF9A6A00)),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Koneksi terputus — menampilkan data terakhir.',
                  style: TextStyle(color: Color(0xFF9A6A00), fontSize: 8.5),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: anak,
      ),
    );
  }
}
