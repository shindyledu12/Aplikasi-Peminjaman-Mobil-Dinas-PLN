import 'package:flutter/material.dart';

import '../../models/driver_task.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/state_views.dart';
import 'driver_task_detail_page.dart';

/// Halaman daftar seluruh penugasan Driver yang masih aktif.
///
/// Dibuka dari tautan "Lihat Semua" di Beranda. Berbeda dengan Beranda yang
/// hanya menampilkan cuplikan, halaman ini menampilkan semua penugasan yang
/// belum selesai beserta tahapnya.
class DriverTaskListPage extends StatefulWidget {
  const DriverTaskListPage({super.key});

  @override
  State<DriverTaskListPage> createState() => _DriverTaskListPageState();
}

class _DriverTaskListPageState extends State<DriverTaskListPage> {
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

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Semua Penugasan'),
      body: SafeArea(top: false, child: _isi(state)),
    );
  }

  Widget _isi(DriverTaskState state) {
    if (state.isLoading && !state.isLoaded) {
      return const LoadingStateView();
    }

    if (state.akunBelumTerhubung) {
      return const EmptyStateView(
        title: 'Akun Belum Terhubung',
        description:
            'Akun Driver ini belum terhubung ke data driver, jadi penugasan '
            'belum bisa ditampilkan. Hubungi Admin untuk memperbarui akun.',
        icon: Icons.link_off_rounded,
      );
    }

    if (state.error != null) {
      return ErrorStateView(message: state.error!, onRetry: _refresh);
    }

    final List<DriverTask> daftar = state.semuaPenugasan;

    if (daftar.isEmpty) {
      return const EmptyStateView(
        title: 'Belum Ada Penugasan',
        description:
            'Penugasan yang masih aktif akan muncul di sini setelah Admin '
            'menugaskan Anda.',
        icon: Icons.inbox_rounded,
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
        itemCount: daftar.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(height: AppSpacing.md),
        itemBuilder: (BuildContext context, int index) {
          final DriverTask task = daftar[index];
          return DriverCard(
            anak: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DriverTaskDetailPage(task: task),
                ),
              ),
              child: Column(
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
                      DriverStageBadge(stage: state.stageOf(task)),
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
                    label: 'Jarak',
                    nilai: task.jarakKm == null
                        ? '-'
                        : '± ${task.jarakKm!.toStringAsFixed(1)} km',
                    ikon: Icons.route_rounded,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
