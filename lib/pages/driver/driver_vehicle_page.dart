import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/driver_task.dart';
import '../../models/vehicle.dart';
import '../../services/api_driver_service.dart';
import '../../services/data_result.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/state_views.dart';
import '../../widgets/vehicle_photo.dart';
import '../vehicle_detail_page.dart';
import 'driver_task_detail_page.dart';
import 'driver_self_fueling_page.dart';

/// Halaman "Kendaraan Saya" milik Driver.
///
/// Menampilkan daftar kendaraan dinas (mobil) yang ditugaskan kepada driver yang
/// sedang login, dibaca langsung dari `dt_kendaraan` (`kd_driver`).
/// Motor dihilangkan karena kendaraan roda dua tidak memerlukan supir/driver.
class DriverVehiclePage extends StatefulWidget {
  const DriverVehiclePage({super.key});

  @override
  State<DriverVehiclePage> createState() => _DriverVehiclePageState();
}

class _DriverVehiclePageState extends State<DriverVehiclePage> {
  bool _sudahMuat = false;
  bool _isLoading = true;
  String? _error;
  List<Vehicle> _vehicles = const <Vehicle>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMuat) {
      return;
    }
    _sudahMuat = true;
    _muat();
  }

  Future<void> _muat({bool paksa = false}) async {
    final identity = driverIdentity(context);
    final String kdDriver = identity.kdDriver.isNotEmpty
        ? identity.kdDriver
        : (DriverTaskStateScope.maybeOf(context)?.kdDriver ?? '');

    if (!paksa && _vehicles.isNotEmpty) {
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    // Refresh juga task state agar status perjalanan/tugas sinkron
    DriverTaskStateScope.maybeOf(context)?.load(
      kdDriver: kdDriver,
      kdUser: identity.kdUser,
      nama: identity.nama,
      noTelp: identity.noTelp,
      paksa: paksa,
    );

    final DriverVehicleService service = ApiDriverVehicleService.create();
    final DataResult<List<Vehicle>> hasil = await service.loadMyVehicles(
      kdDriver: kdDriver,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isLoading = false;
      if (hasil.isSuccess) {
        _vehicles = (hasil.data ?? const <Vehicle>[])
            .where((Vehicle v) => v.type == VehicleType.mobil)
            .toList(growable: false);
        _error = null;
      } else if (hasil.isEmpty) {
        _vehicles = const <Vehicle>[];
        _error = null;
      } else {
        _error = hasil.errorMessage ?? 'Gagal memuat daftar kendaraan.';
      }
    });
  }

  Future<void> _refresh() => _muat(paksa: true);

  void _bukaDetailKendaraan(Vehicle vehicle) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VehicleDetailPage(vehicle: vehicle),
      ),
    );
  }

  void _bukaDetailTugas(DriverTask task) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DriverTaskDetailPage(task: task)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState? taskState = DriverTaskStateScope.maybeOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _Header(),
              Expanded(child: _isi(taskState)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _isi(DriverTaskState? taskState) {
    if (_isLoading && _vehicles.isEmpty) {
      return const LoadingStateView();
    }

    if (_error != null && _vehicles.isEmpty) {
      return ErrorStateView(message: _error!, onRetry: _refresh);
    }

    if (_vehicles.isEmpty) {
      return EmptyStateView(
        title: 'Belum Ada Kendaraan',
        description:
            'Kendaraan dinas yang ditugaskan kepada Anda akan muncul di sini.',
        icon: Icons.directions_car_outlined,
      );
    }

    final List<DriverTask> tasks = taskState?.tasks ?? const <DriverTask>[];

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
        itemCount: _vehicles.length,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(height: AppSpacing.lg),
        itemBuilder: (BuildContext context, int index) {
          final Vehicle vehicle = _vehicles[index];
          final DriverTask? activeTask = _cariTugasUntuk(vehicle, tasks);
          final DriverTaskStage? stage =
              (activeTask != null && taskState != null)
                  ? taskState.stageOf(activeTask)
                  : null;

          return _KartuKendaraan(
            vehicle: vehicle,
            activeTask: activeTask,
            stage: stage,
            onTap: () => _bukaDetailKendaraan(vehicle),
            onTapTask:
                activeTask != null ? () => _bukaDetailTugas(activeTask) : null,
          );
        },
      ),
    );
  }

  DriverTask? _cariTugasUntuk(Vehicle vehicle, List<DriverTask> tasks) {
    for (final DriverTask t in tasks) {
      if (t.ditolak) {
        continue;
      }
      final bool matchKode =
          t.vehicleCode.isNotEmpty &&
          t.vehicleCode.toLowerCase() == vehicle.code.toLowerCase();
      final bool matchPlat =
          t.plateNumber.isNotEmpty &&
          vehicle.plateNumber.isNotEmpty &&
          t.plateNumber.replaceAll(' ', '').toLowerCase() ==
              vehicle.plateNumber.replaceAll(' ', '').toLowerCase();

      if (matchKode || matchPlat) {
        return t;
      }
    }
    return null;
  }
}

/// Judul halaman "Kendaraan Saya".
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
        AppSpacing.pageHorizontal,
        AppSpacing.xl,
      ),
      child: const Row(
        children: <Widget>[
          Icon(
            Icons.directions_car_outlined,
            size: 20,
            color: AppColors.textStrong,
          ),
          SizedBox(width: AppSpacing.md),
          Text(
            'Kendaraan Saya',
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu kendaraan dinas milik driver.
class _KartuKendaraan extends StatelessWidget {
  const _KartuKendaraan({
    required this.vehicle,
    this.activeTask,
    this.stage,
    required this.onTap,
    this.onTapTask,
  });

  final Vehicle vehicle;
  final DriverTask? activeTask;
  final DriverTaskStage? stage;
  final VoidCallback onTap;
  final VoidCallback? onTapTask;

  @override
  Widget build(BuildContext context) {
    final String labelBbm = _namaBbm(vehicle);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.large),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 76,
                    height: 58,
                    child: VehiclePhoto(
                      vehicle: vehicle,
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          vehicle.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          vehicle.plateNumber,
                          style: const TextStyle(
                            color: AppColors.textSubtle,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: <Widget>[
                            if (vehicle.capacity != null)
                              _PillInfo(
                                icon: Icons.people_outline,
                                text: '${vehicle.capacity} org',
                              ),
                            _PillInfo(
                              icon: vehicle.energyType == VehicleEnergyType.listrik
                                  ? Icons.bolt_rounded
                                  : Icons.local_gas_station_outlined,
                              text: labelBbm,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        if (stage != null)
                          _LencanaTahapTask(stage: stage!)
                        else
                          _LencanaStatusKendaraan(status: vehicle.status),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textSubtle,
                  ),
                ],
              ),
              if (activeTask != null && onTapTask != null) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                InkWell(
                  onTap: onTapTask,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.assignment_outlined,
                          size: 14,
                          color: Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Tugas: ${activeTask!.tujuan.isNotEmpty ? activeTask!.tujuan : activeTask!.keperluan}',
                            style: const TextStyle(
                              color: Color(0xFF1D4ED8),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Buka Tugas',
                          style: TextStyle(
                            color: Color(0xFF1D4ED8),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 9,
                          color: Color(0xFF1D4ED8),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DriverSelfFuelingPage(
                          initialVehicle: vehicle,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F7FF),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          vehicle.isElectric
                              ? Icons.bolt_rounded
                              : Icons.local_gas_station_rounded,
                          size: 13,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          vehicle.isElectric
                              ? 'Isi Listrik Mandiri'
                              : 'Isi BBM Mandiri',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _namaBbm(Vehicle v) {
    if (v.energyType == VehicleEnergyType.listrik) {
      return 'Listrik';
    }
    return switch (v.fuelType) {
      VehicleFuelType.pertalite => 'Pertalite',
      VehicleFuelType.pertamax => 'Pertamax',
      VehicleFuelType.pertamaxTurbo => 'Pertamax Turbo',
      VehicleFuelType.dexlite => 'Dexlite',
      VehicleFuelType.solar => 'Solar',
    };
  }
}

/// Chip kecil info spesifikasi kendaraan (kapasitas, jenis bahan bakar).
class _PillInfo extends StatelessWidget {
  const _PillInfo({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 10.5, color: AppColors.textSubtle),
          const SizedBox(width: 3.5),
          Text(
            text,
            style: const TextStyle(
              fontSize: 8.5,
              color: AppColors.textStrong,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lencana status ketersediaan kendaraan (Tersedia, Digunakan, Perawatan).
class _LencanaStatusKendaraan extends StatelessWidget {
  const _LencanaStatusKendaraan({required this.status});

  final VehicleStatus status;

  @override
  Widget build(BuildContext context) {
    final (String label, Color warna) = switch (status) {
      VehicleStatus.tersedia => ('Tersedia', const Color(0xFF14803C)),
      VehicleStatus.digunakan => ('Sedang Digunakan', const Color(0xFFD97706)),
      VehicleStatus.perawatan => ('Perawatan', const Color(0xFFDC2626)),
    };

    return DriverBadge(label: label, warna: warna);
  }
}

/// Lencana tahap penugasan aktif pada kendaraan.
class _LencanaTahapTask extends StatelessWidget {
  const _LencanaTahapTask({required this.stage});

  final DriverTaskStage stage;

  @override
  Widget build(BuildContext context) {
    final (String label, Color warna) = switch (stage) {
      DriverTaskStage.sedangBerjalan => (
        'Sedang Berjalan',
        const Color(0xFF7B61FF),
      ),
      DriverTaskStage.selesai => ('Tersedia', const Color(0xFF14803C)),
      _ => ('Ada Penugasan', const Color(0xFF2563EB)),
    };

    return DriverBadge(label: label, warna: warna);
  }
}
