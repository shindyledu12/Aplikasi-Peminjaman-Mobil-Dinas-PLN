import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../widgets/driver_ui.dart';

/// Layar "Perjalanan Berhasil Diselesaikan".
///
/// Ditampilkan setelah Driver menutup perjalanan. Ringkasan berisi waktu mulai,
/// waktu selesai, jarak tempuh, dan BBM atau daya yang digunakan.
class DriverTripSummaryPage extends StatelessWidget {
  const DriverTripSummaryPage({
    super.key,
    required this.task,
    required this.kmAwal,
    required this.kmAkhir,
    required this.jarak,
  });

  final DriverTask task;
  final double kmAwal;
  final double kmAkhir;
  final double jarak;

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == task.kdPeminjaman,
      orElse: () => task,
    );

    // Jumlah BBM atau daya yang diminta Driver pada pengajuan pengisian.
    final double? kebutuhan = state.requestOf(task.kdPeminjaman)?.kebutuhan;
    final String satuan =
        state.requestOf(task.kdPeminjaman)?.satuanKebutuhan ?? '';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Ringkasan Perjalanan'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.xxl,
            AppSpacing.pageHorizontal,
            AppSpacing.pageBottom,
          ),
          children: <Widget>[
            Center(
              child: Container(
                width: 78,
                height: 78,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F5EA),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  size: 40,
                  color: Color(0xFF14803C),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const Center(
              child: Text(
                'Perjalanan Berhasil Diselesaikan',
                style: TextStyle(
                  color: AppColors.textStrong,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const DriverCardTitle('Detail Perjalanan'),
                  const SizedBox(height: AppSpacing.lg),
                  DriverInfoRow(
                    label: 'Waktu Mulai',
                    nilai: terbaru.perjalanan?.waktuMulai ?? '-',
                  ),
                  DriverInfoRow(
                    label: 'Waktu Selesai',
                    nilai: terbaru.perjalanan?.waktuSelesai ?? '-',
                  ),
                  DriverInfoRow(
                    label: 'Jarak Tempuh',
                    nilai: '${jarak.toStringAsFixed(0)} km',
                  ),
                  DriverInfoRow(
                    label: 'Odometer',
                    nilai:
                        '${kmAwal.toStringAsFixed(0)} km → '
                        '${kmAkhir.toStringAsFixed(0)} km',
                  ),
                  DriverInfoRow(
                    label: terbaru.listrik ? 'Daya Digunakan' : 'BBM Digunakan',
                    nilai: kebutuhan == null
                        ? '-'
                        : '${kebutuhan.toStringAsFixed(0)} $satuan',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            // Peminjam sudah diberi tahu lewat notifikasi, jadi Driver tahu
            // bahwa informasinya sudah sampai.
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F5EA),
                borderRadius: BorderRadius.circular(AppRadius.large),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.notifications_active_outlined,
                    size: 15,
                    color: Color(0xFF14803C),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  const Expanded(
                    child: Text(
                      'Peminjam sudah diberi tahu bahwa perjalanannya selesai.',
                      style: TextStyle(
                        color: Color(0xFF14803C),
                        fontSize: 8.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            DriverPrimaryButton(
              label: 'Lihat Detail Laporan',
              ikon: Icons.description_outlined,
              onPressed: () => Navigator.of(
                context,
              ).popUntil((Route<void> route) => route.isFirst),
            ),
          ],
        ),
      ),
    );
  }
}
