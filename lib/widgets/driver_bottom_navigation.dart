import 'package:flutter/material.dart';

import '../../widgets/app_nav_bar.dart';

/// Bottom Navigation khusus Driver.
///
/// Tiga menu: Beranda, Kendaraan Saya, dan Profil. Notifikasi tidak menjadi
/// menu, melainkan dibuka lewat ikon lonceng di Beranda supaya alur tugas
/// Driver tetap fokus pada tiga hal utama.
///
/// Mengakai [AppNavBar] yang sama dengan area User dan Admin, sehingga tinggi,
/// ukuran ikon, dan warnanya tidak berbeda antar area.
class DriverBottomNavigation extends StatelessWidget {
  const DriverBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return AppNavBar(
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      style: AppNavStyle.flat,
      items: const <AppNavItem>[
        AppNavItem(
          key: 'driver_nav_beranda',
          label: 'Beranda',
          icon: Icons.home_outlined,
        ),
        AppNavItem(
          key: 'driver_nav_kendaraan',
          label: 'Kendaraan Saya',
          icon: Icons.directions_car_outlined,
        ),
        AppNavItem(
          key: 'driver_nav_pengisian',
          label: 'Pengisian Energi',
          icon: Icons.local_gas_station_outlined,
        ),
        AppNavItem(
          key: 'driver_nav_profil',
          label: 'Profil',
          icon: Icons.person_outline,
        ),
      ],
    );
  }
}
