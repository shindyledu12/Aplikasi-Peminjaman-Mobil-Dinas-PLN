import 'dart:async';

import 'package:flutter/material.dart';

import '../state/driver_task_state.dart';
import '../utils/driver_identity.dart';

/// Sinkronisasi status tugas dan persetujuan Admin secara otomatis tanpa reload.
///
/// Menyediakan polling berkala yang ringan (`refreshDiamDiam`) serta pembaruan
/// otomatis ketika aplikasi kembali aktif ke layar (`AppLifecycleState.resumed`),
/// sehingga perubahan status setelah Admin menyetujui pengajuan langsung tampak
/// di layar Driver.
mixin DriverAutoSyncMixin<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  Timer? _syncTimer;
  bool _appAktif = true;

  /// Interval pengecekan otomatis ke server saat [perluAutoSync] bernilai true.
  Duration get intervalAutoSync => const Duration(seconds: 4);

  /// Mengontrol apakah polling berkala aktif saat ini.
  bool get perluAutoSync => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = Timer.periodic(intervalAutoSync, (_) {
      if (!mounted || !_appAktif || !perluAutoSync) {
        return;
      }
      unawaited(syncStatusSekarang());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appAktif = state == AppLifecycleState.resumed;
    if (_appAktif && mounted) {
      unawaited(syncStatusSekarang());
    }
  }

  /// Memicu pemuatan ulang diam-diam dari [DriverTaskState] bila tersedia.
  Future<void> syncStatusSekarang() async {
    if (!mounted) {
      return;
    }
    final DriverTaskState? taskState = DriverTaskStateScope.maybeOf(context);
    if (taskState == null) {
      return;
    }
    final identity = driverIdentity(context);
    await taskState.refreshDiamDiam(
      kdDriver: identity.kdDriver,
      kdUser: identity.kdUser,
      nama: identity.nama,
      noTelp: identity.noTelp,
    );
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _syncTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
