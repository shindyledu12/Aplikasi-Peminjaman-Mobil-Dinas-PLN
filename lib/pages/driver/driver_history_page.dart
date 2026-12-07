import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/state_views.dart';

/// Halaman "Riwayat Tugas" Driver.
///
/// Menampilkan penugasan yang sudah selesai, beserta jarak tempuh dan waktu
/// perjalanannya. Data diambil dari penugasan Driver yang sudah berstatus
/// selesai, jadi tetap sinkron dengan server.
class DriverHistoryPage extends StatefulWidget {
  const DriverHistoryPage({super.key});

  @override
  State<DriverHistoryPage> createState() => _DriverHistoryPageState();
}

class _DriverHistoryPageState extends State<DriverHistoryPage> {
  bool _sudahMuat = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMuat) {
      return;
    }
    _sudahMuat = true;

    DriverTaskStateScope.maybeOf(context)?.load(
      kdDriver: driverIdentity(context).kdDriver,
      kdUser: driverIdentity(context).kdUser,
      nama: driverIdentity(context).nama,
      noTelp: driverIdentity(context).noTelp,
      paksa: true,
    );
  }

  Future<void> _refresh() async {
    await DriverTaskStateScope.of(context).load(
      kdDriver: driverIdentity(context).kdDriver,
      kdUser: driverIdentity(context).kdUser,
      nama: driverIdentity(context).nama,
      noTelp: driverIdentity(context).noTelp,
      paksa: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState state = DriverTaskStateScope.of(context);

    final List<DriverTask> riwayat = state.tasks
        .where((DriverTask t) => t.riwayat)
        .toList(growable: false);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Riwayat Tugas'),
      body: SafeArea(top: false, child: _isi(state, riwayat)),
    );
  }

  Widget _isi(DriverTaskState state, List<DriverTask> riwayat) {
    if (state.isLoading && !state.isLoaded) {
      return const LoadingStateView();
    }

    if (state.error != null) {
      return ErrorStateView(message: state.error!, onRetry: _refresh);
    }

    if (riwayat.isEmpty) {
      return const EmptyStateView(
        title: 'Belum Ada Riwayat',
        description:
            'Tugas yang sudah selesai akan muncul di sini beserta jarak '
            'tempuhnya.',
        icon: Icons.history_rounded,
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: AppColors.primary,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageHorizontal,
          AppSpacing.xl,
          AppSpacing.pageHorizontal,
          AppSpacing.pageBottom,
        ),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: riwayat.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(height: AppSpacing.md),
        itemBuilder: (BuildContext context, int index) =>
            _KartuRiwayat(task: riwayat[index]),
      ),
    );
  }
}

/// Kartu satu perjalanan yang sudah selesai.
class _KartuRiwayat extends StatelessWidget {
  const _KartuRiwayat({required this.task});

  final DriverTask task;

  @override
  Widget build(BuildContext context) {
    final double? jarak = task.perjalanan?.jarakTempuh;

    return DriverCard(
      anak: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '#${task.kdPeminjaman}',
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const DriverBadge(
                label: 'Selesai',
                warna: Color(0xFF14803C),
                ikon: Icons.check_circle_rounded,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          DriverInfoRow(
            label: 'Tujuan',
            nilai: task.tujuan,
            ikon: Icons.place_rounded,
          ),
          DriverInfoRow(
            label: 'Kendaraan',
            nilai:
                '${task.namaKendaraan.isEmpty ? task.vehicleName : task.namaKendaraan}'
                ' - ${task.plat.isEmpty ? task.plateNumber : task.plat}',
            ikon: Icons.directions_car_rounded,
          ),
          DriverInfoRow(
            label: 'Jarak Tempuh',
            nilai: jarak == null
                ? (task.jarakKm == null
                      ? '-'
                      : '± ${task.jarakKm!.toStringAsFixed(1)} km')
                : '${jarak.toStringAsFixed(0)} km',
            ikon: Icons.route_rounded,
          ),
          DriverInfoRow(
            label: 'Waktu Mulai',
            nilai: task.perjalanan?.waktuMulai ?? '-',
            ikon: Icons.schedule_rounded,
          ),
          DriverInfoRow(
            label: 'Waktu Selesai',
            nilai: task.perjalanan?.waktuSelesai ?? '-',
            ikon: Icons.flag_rounded,
          ),
        ],
      ),
    );
  }
}
