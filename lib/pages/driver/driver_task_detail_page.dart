import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../widgets/driver_auto_sync.dart';
import '../../widgets/driver_ui.dart';
import 'driver_receipt_page.dart';
import 'driver_trip_page.dart';
import 'driver_waiting_page.dart';
import 'fueling_request_page.dart';

/// Detail penugasan Driver, dengan tombol "Terima Pengajuan".
///
/// Layar ini menampilkan nomor penugasan, jenis tugas, jadwal, tujuan, jarak,
/// dan catatan. Setelah Driver menerimanya, halaman langsung membuka form
/// pengajuan BBM atau daya.
class DriverTaskDetailPage extends StatefulWidget {
  const DriverTaskDetailPage({super.key, required this.task});

  final DriverTask task;

  @override
  State<DriverTaskDetailPage> createState() => _DriverTaskDetailPageState();
}

class _DriverTaskDetailPageState extends State<DriverTaskDetailPage>
    with WidgetsBindingObserver, DriverAutoSyncMixin<DriverTaskDetailPage> {
  bool _memproses = false;

  DriverTask get _task => widget.task;

  @override
  Duration get intervalAutoSync => const Duration(seconds: 3);

  @override
  bool get perluAutoSync {
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    if (state == null) {
      return false;
    }
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );
    return state.stageOf(terbaru) ==
        DriverTaskStage.menungguPersetujuanPengisian;
  }

  @override
  void initState() {
    super.initState();

    // Status pengajuan pengisian bisa berubah di panel Admin tanpa Driver
    // melakukan apa pun. Jadi datanya dimuat ulang diam-diam saat halaman
    // dibuka, supaya tombolnya langsung sesuai tahap terbaru.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        syncStatusSekarang();
      }
    });
  }

  Future<void> _terima() async {
    final DriverTaskState state = DriverTaskStateScope.of(context);

    setState(() => _memproses = true);
    final String? error = await state.acceptTask(_task);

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

    final bool? inginPengisian = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
        title: const Row(
          children: <Widget>[
            Icon(Icons.check_circle_rounded, color: Color(0xFF14803C), size: 22),
            SizedBox(width: 8),
            Text(
              'Penugasan Diterima',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textStrong,
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda ingin mengajukan pengisian BBM / daya terlebih dahulu sebelum memulai perjalanan?',
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textMuted,
            height: 1.4,
          ),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
            ),
            child: const Text('Langsung Berangkat', style: TextStyle(fontSize: 11)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
            ),
            child: const Text('Ajukan BBM/Daya', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );

    if (!mounted) {
      return;
    }

    if (inginPengisian == true) {
      await _bukaForm(state);
    } else {
      await _bukaPerjalanan(state);
    }
  }

  Future<void> _bukaForm(DriverTaskState state) async {
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );

    if (!mounted) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FuelingRequestPage(task: terbaru),
      ),
    );

    if (mounted) {
      setState(() {});
      syncStatusSekarang();
    }
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );
    final DriverTaskStage tahap = state.stageOf(terbaru);
    final request = state.requestOf(terbaru.kdPeminjaman);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Detail Penugasan'),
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
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '#${_task.kdPeminjaman}',
                          style: const TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      DriverStageBadge(stage: tahap),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _task.jenisTugas.isEmpty
                        ? 'Pengantaran Dokumen'
                        : _task.jenisTugas,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const DriverCardTitle('Informasi Pengajuan'),
                  const SizedBox(height: AppSpacing.lg),
                  DriverInfoRow(
                    label: 'Jenis Tugas',
                    nilai: _task.jenisTugas.isEmpty
                        ? 'Pengantaran Dokumen'
                        : _task.jenisTugas,
                  ),
                  DriverInfoRow(
                    label: 'Tujuan',
                    nilai: _task.tujuan,
                    ikon: Icons.place_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Titik Jemput',
                    nilai: _task.lokasiJemput.isEmpty
                        ? 'UP3 Magelang'
                        : _task.lokasiJemput,
                    ikon: Icons.my_location_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Jarak',
                    nilai: _task.jarakKm == null
                        ? '-'
                        : '± ${_task.jarakKm!.toStringAsFixed(1)} km',
                    ikon: Icons.route_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Jadwal',
                    nilai: _jadwal,
                    ikon: Icons.schedule_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Peminjam',
                    nilai: _task.namaPeminjam.isEmpty
                        ? _task.borrowerName
                        : _task.namaPeminjam,
                    ikon: Icons.person_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Kendaraan',
                    nilai: _task.namaKendaraan.isEmpty
                        ? _task.vehicleName
                        : _task.namaKendaraan,
                    ikon: Icons.directions_car_rounded,
                  ),
                  DriverInfoRow(
                    label: 'Nomor Polisi',
                    nilai: _task.plat.isEmpty ? _task.plateNumber : _task.plat,
                    ikon: Icons.badge_outlined,
                  ),
                  if (_catatan.isNotEmpty)
                    DriverInfoRow(
                      label: 'Catatan',
                      nilai: _catatan,
                      ikon: Icons.sticky_note_2_rounded,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),

            // Tombol aksi mengikuti tahap Driver.
            if (tahap == DriverTaskStage.selesai)
              DriverPrimaryButton(
                label: 'Lihat Ringkasan',
                ikon: Icons.check_circle_rounded,
                onPressed: () => _bukaPerjalanan(state),
              )
            else if (tahap == DriverTaskStage.sedangBerjalan)
              DriverPrimaryButton(
                label: 'Lanjutkan Perjalanan',
                ikon: Icons.alt_route_rounded,
                onPressed: () => _bukaPerjalanan(state),
              )
            else if (request != null &&
                request.disetujui &&
                !request.punyaFotoStruk) ...<Widget>[
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F5EA),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  border: Border.all(color: const Color(0xFFBBE6CB)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Color(0xFF14803C),
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Pengajuan pengisian Anda telah disetujui Admin. '
                        'Silakan masukkan bukti struk pembelian BBM/listrik '
                        'terlebih dahulu.',
                        style: TextStyle(
                          color: Color(0xFF166534),
                          fontSize: 9.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DriverPrimaryButton(
                label: 'Masukkan Bukti Struk',
                ikon: Icons.receipt_long_rounded,
                onPressed: () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            DriverReceiptPage(task: terbaru, request: request),
                      ),
                    )
                    .then((_) => syncStatusSekarang()),
              ),
            ] else if (tahap == DriverTaskStage.siapBerangkat)
              DriverPrimaryButton(
                label: 'Mulai Perjalanan',
                ikon: Icons.play_arrow_rounded,
                onPressed: () => _bukaPerjalanan(state),
              )
            else if (tahap == DriverTaskStage.menungguPersetujuanPengisian) ...<Widget>[
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 16,
                      color: Color(0xFFB45309),
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Pengajuan pengisian sedang menunggu persetujuan Admin. '
                        'Setelah disetujui, Anda dapat memasukkan bukti struk.',
                        style: TextStyle(
                          color: Color(0xFF92400E),
                          fontSize: 9.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              DriverPrimaryButton(
                label: 'Lihat Status Pengajuan',
                ikon: Icons.hourglass_top_rounded,
                onPressed: () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) => DriverWaitingPage(task: terbaru),
                      ),
                    )
                    .then((_) => syncStatusSekarang()),
              ),
            ] else if (terbaru.accDriver) ...<Widget>[
              if (request != null && request.ditolak) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                    border: Border.all(color: const Color(0xFFF5B7B1)),
                  ),
                  child: Text(
                    (request.catatanAdmin ?? '').isNotEmpty
                        ? 'Pengajuan pengisian ditolak: ${request.catatanAdmin}'
                        : 'Pengajuan pengisian sebelumnya ditolak Admin.',
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 9.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
              DriverPrimaryButton(
                label: 'Mulai Perjalanan',
                ikon: Icons.play_arrow_rounded,
                onPressed: () => _bukaPerjalanan(state),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: () => _bukaForm(state),
                icon: const Icon(Icons.local_gas_station_rounded, size: 16),
                label: const Text('Ajukan Pengisian BBM / Daya'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ] else
              DriverPrimaryButton(
                label: 'Terima Pengajuan',
                ikon: Icons.check_rounded,
                busy: _memproses,
                onPressed: _terima,
              ),
          ],
        ),
      ),
    );
  }

  /// Membuka layar perjalanan, tempat Driver memulai atau menyelesaikan trip.
  Future<void> _bukaPerjalanan(DriverTaskState state) async {
    final DriverTask terbaru = state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == _task.kdPeminjaman,
      orElse: () => _task,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DriverTripPage(task: terbaru)),
    );

    if (mounted) {
      setState(() {});
    }
  }

  /// Catatan penugasan; memakai `catatan` kalau ada, kalau tidak memakai
  /// `keperluan` dari pengajuan peminjaman.
  String get _catatan {
    final String? catatan = _task.catatan;
    if (catatan != null && catatan.isNotEmpty) {
      return catatan;
    }
    return _task.keperluan;
  }

  /// Jadwal rencana, mis. "08:00 - 10:00" atau tanggalnya saja.
  String get _jadwal {
    final String mulai = _task.jamMulai.isEmpty
        ? _task.tanggalMulai
        : _task.jamMulai;
    final String selesai = _task.jamSelesai.isEmpty
        ? _task.tanggalSelesai
        : _task.jamSelesai;

    if (mulai.isEmpty && selesai.isEmpty) {
      return '-';
    }
    if (mulai == selesai) {
      return '$mulai - ${_task.tanggalSelesai}';
    }
    return '$mulai - $selesai';
  }
}
