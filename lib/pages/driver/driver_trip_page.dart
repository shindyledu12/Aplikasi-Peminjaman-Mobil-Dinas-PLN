import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../widgets/driver_ui.dart';
import 'driver_receipt_page.dart';
import 'driver_trip_confirm_page.dart';

/// Layar perjalanan Driver.
///
/// Satu layar untuk dua keadaan: saat perjalanan belum dimulai (ada tombol
/// "Mulai Perjalanan") dan saat sedang berjalan (ada tombol "Selesaikan
/// Perjalanan").
///
/// Sesuai kebutuhan, peta tidak ditampilkan pada layar ini agar operasional
/// Driver tetap ringan, cepat, dan tidak terganggu kendala koneksi map/GPS.
/// Peta hanya digunakan pada saat penentuan rute dan perhitungan estimasi jarak
/// awal sampai tujuan (untuk keperluan pengajuan BBM/daya).
///
/// Pengisian bukti struk pembelian BBM atau daya dilakukan di layar berikutnya
/// ("Selesaikan Perjalanan") setelah perjalanan selesai.
class DriverTripPage extends StatefulWidget {
  const DriverTripPage({super.key, required this.task});

  final DriverTask task;

  @override
  State<DriverTripPage> createState() => _DriverTripPageState();
}

class _DriverTripPageState extends State<DriverTripPage> {
  bool _memproses = false;

  DriverTask get _task => widget.task;

  Future<void> _mulai() async {
    final DriverTaskState state = DriverTaskStateScope.of(context);

    setState(() => _memproses = true);
    final String? error = await state.startTrip(_task);

    if (!mounted) {
      return;
    }
    setState(() => _memproses = false);

    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    // Data perjalanan dimuat ulang: tombol berubah menjadi "Selesaikan Perjalanan".
    setState(() {});
  }

  Future<void> _selesai() async {
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DriverTripConfirmPage(task: terbaru),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );

    final bool berjalan = terbaru.sedangBerjalan;
    final FillingRequest? request = state.requestOf(terbaru.kdPeminjaman);
    final bool bbmDisetujui = request?.disetujui ?? false;
    final bool perluStruk =
        request != null && request.disetujui && !request.punyaFotoStruk;

    final String perkiraanJarak = terbaru.jarakKm != null
        ? '${terbaru.jarakKm!.toStringAsFixed(1)} km'
        : '-';
    final String estimasiTiba = _estimasiTiba(terbaru);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DriverAppBar(
        judul: berjalan ? 'Dalam Perjalanan' : 'Mulai Perjalanan',
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
            AppSpacing.pageHorizontal,
            AppSpacing.pageBottom,
          ),
          children: <Widget>[
            // Kartu Ringkasan Penugasan & Kendaraan
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '#${terbaru.kdPeminjaman}',
                          style: const TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DriverBadge(
                        label: berjalan ? 'Dalam Perjalanan' : 'Disetujui',
                        warna: berjalan
                            ? const Color(0xFF7B61FF)
                            : const Color(0xFF14803C),
                        ikon: berjalan
                            ? Icons.alt_route_rounded
                            : Icons.check_circle_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    terbaru.jenisTugas.isEmpty
                        ? (terbaru.keperluan.isEmpty
                            ? 'Perjalanan Dinas'
                            : terbaru.keperluan)
                        : terbaru.jenisTugas,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${terbaru.namaKendaraan.isEmpty ? terbaru.vehicleName : terbaru.namaKendaraan}'
                    ' - ${terbaru.plat.isEmpty ? terbaru.plateNumber : terbaru.plat}',
                    style: const TextStyle(
                      color: AppColors.textStrong,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Kartu Status Kesiapan / Sedang Berjalan
            _StatusPerjalananBanner(
              berjalan: berjalan,
              bbmDisetujui: bbmDisetujui,
              perluStruk: perluStruk,
            ),
            const SizedBox(height: AppSpacing.lg),

            // Kartu Visual Rute Perjalanan
            _KartuRutePerjalanan(task: terbaru),
            const SizedBox(height: AppSpacing.lg),

            // Kartu Perkiraan Jarak & Estimasi Tiba
            DriverCard(
              anak: Row(
                children: <Widget>[
                  Expanded(
                    child: _Angka(
                      label: 'Perkiraan Jarak',
                      nilai: perkiraanJarak,
                    ),
                  ),
                  Expanded(
                    child: _Angka(
                      label: 'Estimasi Tiba',
                      nilai: estimasiTiba,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xxl),

            // Tombol Aksi: Mulai Perjalanan / Masukkan Bukti Struk / Selesaikan Perjalanan
            if (berjalan)
              DriverPrimaryButton(
                label: 'Selesaikan Perjalanan',
                ikon: Icons.flag_rounded,
                onPressed: _selesai,
              )
            else if (perluStruk)
              DriverPrimaryButton(
                label: 'Masukkan Bukti Struk',
                ikon: Icons.receipt_long_rounded,
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        DriverReceiptPage(task: terbaru, request: request),
                  ),
                ),
              )
            else
              DriverPrimaryButton(
                label: 'Mulai Perjalanan',
                ikon: Icons.play_arrow_rounded,
                busy: _memproses,
                onPressed: _mulai,
              ),
          ],
        ),
      ),
    );
  }

  /// Perkiraan tiba, dihitung dari jadwal rencana.
  String _estimasiTiba(DriverTask task) {
    if (task.jamSelesai.isNotEmpty) {
      return task.jamSelesai;
    }
    if (task.returnTime.isNotEmpty) {
      return task.returnTime;
    }
    return '-';
  }
}

/// Kartu visual rute penjemputan dan tujuan perjalanan tanpa map.
class _KartuRutePerjalanan extends StatelessWidget {
  const _KartuRutePerjalanan({required this.task});

  final DriverTask task;

  @override
  Widget build(BuildContext context) {
    final String asal = task.lokasiJemput.isEmpty
        ? 'Kantor UP3 Magelang'
        : task.lokasiJemput;
    final String tujuan = task.tujuan.isEmpty ? '-' : task.tujuan;
    final String jarakTeks = task.jarakKm != null
        ? '${task.jarakKm!.toStringAsFixed(1)} km'
        : '-';

    return DriverCard(
      anak: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.alt_route_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              const Text(
                'Rute Perjalanan',
                style: TextStyle(
                  color: AppColors.textStrong,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Estimasi $jarakTeks',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Titik Asal
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.radio_button_checked,
                  size: 15,
                  color: Color(0xFF14803C),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Titik Keberangkatan (Penjemputan)',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      asal,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Garis Penghubung
          Padding(
            padding: const EdgeInsets.only(left: 6.5),
            child: Row(
              children: <Widget>[
                Container(
                  width: 2,
                  height: 26,
                  color: const Color(0xFFCBD5E1),
                ),
                const SizedBox(width: AppSpacing.lg),
                const Icon(
                  Icons.arrow_downward_rounded,
                  size: 12,
                  color: AppColors.textSubtle,
                ),
                const SizedBox(width: 4),
                Text(
                  'Rute Perjalanan: $jarakTeks',
                  style: const TextStyle(
                    color: AppColors.textSubtle,
                    fontSize: 8,
                  ),
                ),
              ],
            ),
          ),

          // Titik Tujuan
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 16,
                  color: Color(0xFFE53935),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Titik Tujuan',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tujuan,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Banner status kesiapan atau indikasi perjalanan aktif.
class _StatusPerjalananBanner extends StatelessWidget {
  const _StatusPerjalananBanner({
    required this.berjalan,
    this.bbmDisetujui = false,
    this.perluStruk = false,
  });

  final bool berjalan;
  final bool bbmDisetujui;
  final bool perluStruk;

  @override
  Widget build(BuildContext context) {
    if (berjalan) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F3FF),
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: Border.all(color: const Color(0xFFDDD6FE)),
        ),
        child: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: Color(0xFF7B61FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.drive_eta_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Perjalanan Sedang Berlangsung',
                    style: TextStyle(
                      color: Color(0xFF5B21B6),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Perjalanan menuju lokasi tujuan sedang berjalan sesuai penugasan.',
                    style: TextStyle(
                      color: Color(0xFF7C3AED),
                      fontSize: 8,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF7B61FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'AKTIF',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 7.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final String pesan = perluStruk
        ? 'Pengajuan pengisian BBM/daya telah disetujui Admin. Silakan masukkan bukti struk pembelian terlebih dahulu sebelum memulai perjalanan.'
        : (bbmDisetujui
              ? 'Pengajuan pengisian BBM/daya telah disetujui dan bukti struk tersimpan. Tekan tombol Mulai Perjalanan saat siap berangkat.'
              : 'Penugasan siap dijalankan. Tekan tombol Mulai Perjalanan saat siap berangkat.');

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: const Color(0xFFD3E4F7)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 8.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dua angka di dalam kartu, mis. "Perkiraan Jarak" dan "Estimasi Tiba".
class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(color: AppColors.textSubtle, fontSize: 8),
        ),
        const SizedBox(height: 2),
        Text(
          nilai,
          style: const TextStyle(
            color: AppColors.textStrong,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
