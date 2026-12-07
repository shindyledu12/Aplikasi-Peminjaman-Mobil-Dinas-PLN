import 'package:flutter/material.dart';

import '../../models/user_role.dart';
import '../../state/auth_state.dart';
import '../../widgets/driver_auto_sync.dart';
import '../../widgets/driver_bottom_navigation.dart';
import '../../widgets/session_guard.dart';
import 'driver_energy_page.dart';
import 'driver_home_page.dart';
import 'driver_profile_page.dart';
import 'driver_vehicle_page.dart';

/// Shell area Driver: satu-satunya tempat yang menyimpan tab aktif.
///
/// Empat halaman hidup di dalam satu [IndexedStack] dengan Bottom Navigation
/// sebagai satu-satunya navbar, persis seperti shell User dan shell Admin.
/// Karena tidak ada `Navigator` untuk berpindah tab, setiap menu pasti membuka
/// halaman yang ditujunya dan tidak ada halaman yang tertukar.
///
/// Notifikasi sengaja bukan tab. Halaman itu dibuka dari ikon lonceng di
/// Beranda lewat [openDriverNotification], jadi hanya ada satu halaman
/// notifikasi dan tidak ada duplikat.
class DriverShellPage extends StatefulWidget {
  const DriverShellPage({super.key, this.initialIndex = 0});

  static const int indexBeranda = 0;
  static const int indexKendaraan = 1;
  static const int indexPengisian = 2;
  static const int indexProfil = 3;

  final int initialIndex;

  @override
  State<DriverShellPage> createState() => _DriverShellPageState();
}

class _DriverShellPageState extends State<DriverShellPage>
    with WidgetsBindingObserver, DriverAutoSyncMixin<DriverShellPage> {
  static final List<Widget> _pages = <Widget>[
    const DriverHomePage(),
    const DriverVehiclePage(),
    const DriverEnergyPage(),
    const DriverProfilePage(),
  ];

  late int _selectedIndex = widget.initialIndex;

  @override
  Duration get intervalAutoSync => const Duration(seconds: 5);

  void _onTabSelected(int index) {
    if (index != _selectedIndex) {
      setState(() {
        _selectedIndex = index;
      });
    }
    syncStatusSekarang();
  }

  @override
  Widget build(BuildContext context) {
    return SessionGuard(
      role: UserRole.driver,
      boleh: () {
        final AuthState? auth = AuthStateScope.maybeOf(context);

        // Tanpa AuthStateScope, halaman ini digambar di luar konteks sesi
        // aplikasi (pratinjau atau widget test). `main.dart` selalu
        // menyediakan scope ini, jadi penjagaan tetap berlaku di aplikasi.
        if (auth == null) {
          return true;
        }

        return auth.isSignedIn && auth.isDriver;
      },
      child: Scaffold(
        body: IndexedStack(index: _selectedIndex, children: _pages),
        bottomNavigationBar: DriverBottomNavigation(
          selectedIndex: _selectedIndex,
          onSelected: _onTabSelected,
        ),
      ),
    );
  }
}

/// Membuat tab shell Driver aktif bisa diakses dari halaman mana pun tanpa
/// harus berpindah route.
class DriverShellScope extends InheritedWidget {
  const DriverShellScope({
    super.key,
    required this.currentIndex,
    required this.selectTab,
    required super.child,
  });

  final int currentIndex;
  final ValueChanged<int> selectTab;

  static DriverShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DriverShellScope>();

  @override
  bool updateShouldNotify(DriverShellScope oldWidget) =>
      oldWidget.currentIndex != currentIndex;
}

/// Membuka area Driver sebagai root, membuang halaman sebelumnya dari stack.
///
/// Dipanggil setelah login berhasil untuk akun Driver dan saat memulihkan
/// sesi dari perangkat.
void openDriverAsRoot(BuildContext context, {int initialIndex = 0}) {
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(
      builder: (_) => DriverShellPage(initialIndex: initialIndex),
    ),
    (Route<void> route) => false,
  );
}

/// Membuka shell Driver pada tab tertentu tanpa membuat halaman baru.
void openDriverTab(BuildContext context, {required int index}) {
  final DriverShellScope? shell = DriverShellScope.maybeOf(context);
  if (shell != null) {
    shell.selectTab(index);
    return;
  }

  openDriverAsRoot(context, initialIndex: index);
}
