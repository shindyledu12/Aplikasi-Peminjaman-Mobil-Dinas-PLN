import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_auto_sync.dart';
import '../../widgets/driver_ui.dart';
import 'driver_receipt_page.dart';
import 'driver_trip_page.dart';
import 'fueling_request_page.dart';

/// Layar status pengajuan pengisian Driver ("Menunggu Persetujuan Admin").
///
/// Pengajuan Driver sudah terkirim dan sedang ditunggu Admin. Setelah Admin
/// menyetujui, layar ini langsung menampilkan tombol untuk memasukkan bukti
/// struk pembelian BBM/daya listrik sebelum memulai perjalanan.
class DriverWaitingPage extends StatefulWidget {
  const DriverWaitingPage({super.key, required this.task});

  final DriverTask task;

  @override
  State<DriverWaitingPage> createState() => _DriverWaitingPageState();
}

class _DriverWaitingPageState extends State<DriverWaitingPage>
    with WidgetsBindingObserver, DriverAutoSyncMixin<DriverWaitingPage> {
  @override
  Duration get intervalAutoSync => const Duration(seconds: 3);

  @override
  bool get perluAutoSync {
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    final FillingRequest? request = state?.requestOf(widget.task.kdPeminjaman);
    return request == null || (!request.disetujui && !request.ditolak);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => syncStatusSekarang());
  }

  Future<void> _muat() async {
    if (!mounted) {
      return;
    }
    final identity = driverIdentity(context);
    await DriverTaskStateScope.maybeOf(context)?.load(
      kdDriver: identity.kdDriver,
      kdUser: identity.kdUser,
      nama: identity.nama,
      noTelp: identity.noTelp,
      paksa: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == widget.task.kdPeminjaman,
      orElse: () => widget.task,
    );
    final FillingRequest? request = state.requestOf(widget.task.kdPeminjaman);

    final bool disetujui = request != null && request.disetujui;
    final bool sudahUploadStruk = request != null && request.punyaFotoStruk;
    final bool ditolak = request != null && request.ditolak;

    final (
      Color bgIcon,
      Color fgIcon,
      IconData icon,
      String judul,
      String deskripsi,
    ) = switch ((disetujui, sudahUploadStruk, ditolak)) {
      (true, false, _) => (
        const Color(0xFFE3F5EA),
        const Color(0xFF14803C),
        Icons.check_circle_rounded,
        'Pengajuan Disetujui Admin',
        'Pengajuan BBM atau Daya Anda telah disetujui. Silakan lakukan '
            'pengisian dan masukkan bukti struk pembelian sebelum memulai '
            'perjalanan.',
      ),
      (true, true, _) => (
        const Color(0xFFE3F5EA),
        const Color(0xFF14803C),
        Icons.check_circle_rounded,
        'Bukti Struk Tersimpan',
        'Bukti struk pembelian sudah diunggah. Anda siap memulai perjalanan.',
      ),
      (_, _, true) => (
        const Color(0xFFFDECEC),
        AppColors.danger,
        Icons.cancel_rounded,
        'Pengajuan Ditolak Admin',
        (request?.catatanAdmin ?? '').isNotEmpty
            ? 'Alasan penolakan: ${request?.catatanAdmin}'
            : 'Pengajuan pengisian ditolak oleh Admin. Silakan ajukan ulang '
                  'atau langsung mulai perjalanan.',
      ),
      _ => (
        const Color(0xFFE4F0FF),
        AppColors.primary,
        Icons.access_time_filled_rounded,
        'Menunggu Persetujuan Admin',
        'Pengajuan BBM atau Daya Anda telah terkirim. Mohon menunggu '
            'persetujuan dari admin sebelum memulai perjalanan.',
      ),
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DriverAppBar(
        judul: 'Status Pengajuan',
        aksi: <Widget>[
          IconButton(
            onPressed: _muat,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Periksa status',
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _muat,
          color: AppColors.primary,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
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
                  decoration: BoxDecoration(
                    color: bgIcon,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 38, color: fgIcon),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Center(
                child: Text(
                  judul,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xl,
                  ),
                  child: Text(
                    deskripsi,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              DriverCard(
                anak: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const DriverCardTitle('Detail Pengajuan'),
                    const SizedBox(height: AppSpacing.lg),
                    DriverInfoRow(
                      label: 'Jenis Pengajuan',
                      nilai: request == null
                          ? 'BBM'
                          : (request.energi == EnergyKind.listrik
                                ? 'Daya Listrik'
                                : 'BBM'),
                    ),
                    DriverInfoRow(
                      label: 'Jumlah',
                      nilai: request == null || request.kebutuhan == null
                          ? '-'
                          : '${request.kebutuhan} ${request.satuanKebutuhan}',
                    ),
                    if (request != null && request.jenisBbm.isNotEmpty)
                      DriverInfoRow(label: 'Jenis BBM', nilai: request.jenisBbm),
                    DriverInfoRow(
                      label: 'Waktu Kirim',
                      nilai: request == null || request.tanggal.isEmpty
                          ? '-'
                          : request.tanggal,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              if (!disetujui && !ditolak) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(AppRadius.large),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'Setelah Admin menyetujui pengajuan ini, Anda akan '
                          'diminta memasukkan bukti struk pembelian BBM/listrik '
                          'sebelum memulai perjalanan.',
                          style: TextStyle(
                            color: AppColors.primary,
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
                  label: 'Periksa Status Persetujuan',
                  ikon: Icons.refresh_rounded,
                  busy: state.isLoading,
                  onPressed: _muat,
                ),
              ] else if (disetujui && !sudahUploadStruk) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                DriverPrimaryButton(
                  label: 'Masukkan Bukti Struk',
                  ikon: Icons.receipt_long_rounded,
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DriverReceiptPage(task: terbaru, request: request),
                    ),
                  ),
                ),
              ] else if (disetujui && sudahUploadStruk) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                DriverPrimaryButton(
                  label: 'Mulai Perjalanan',
                  ikon: Icons.play_arrow_rounded,
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverTripPage(task: terbaru),
                    ),
                  ),
                ),
              ] else if (ditolak) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                DriverPrimaryButton(
                  label: 'Ajukan Ulang Pengisian',
                  ikon: Icons.local_gas_station_rounded,
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => FuelingRequestPage(task: terbaru),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  label: const Text('Mulai Perjalanan Tanpa Pengisian'),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(
                      color: AppColors.primary,
                      width: 1.2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverTripPage(task: terbaru),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
