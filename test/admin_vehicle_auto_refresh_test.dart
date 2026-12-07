import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/data/admin_vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_navigation.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_vehicle_page.dart';
import 'package:flutter_application_plnmobile/state/admin_auth_state.dart';
import 'package:flutter_application_plnmobile/state/admin_dashboard_state.dart';
import 'package:flutter_application_plnmobile/state/admin_loan_state.dart';
import 'package:flutter_application_plnmobile/state/admin_notification_state.dart';
import 'package:flutter_application_plnmobile/state/admin_vehicle_state.dart';

import 'helpers/fake_data_services.dart';

/// Memastikan Daftar Kendaraan milik Admin ikut terupdate otomatis setelah
/// user selesai meminjam kendaraan sehingga statusnya kembali menjadi
/// Tersedia.
///
/// Semua halaman Admin hidup di dalam satu `IndexedStack`, jadi tanpa
/// pemuatan ulang saat tabnya dibuka, status kendaraan yang baru berubah di
/// server tidak akan pernah terlihat.
void main() {
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);

  tearDown(() => fakeAdminVehicles(null));

  const Vehicle dipinjam = Vehicle(
    name: 'Toyota Avanza',
    code: 'M001',
    plateNumber: 'AA 0989 BB',
    type: VehicleType.mobil,
    status: VehicleStatus.digunakan,
    imageAsset: 'assets/img/mobil.png',
  );

  const Vehicle kembali = Vehicle(
    name: 'Toyota Avanza',
    code: 'M001',
    plateNumber: 'AA 0989 BB',
    type: VehicleType.mobil,
    status: VehicleStatus.tersedia,
    imageAsset: 'assets/img/mobil.png',
  );

  /// Tombol navbar Admin; labelnya huruf besar persis seperti di widget.
  Finder navbarKendaraan() =>
      find.byKey(const ValueKey('admin_bottom_nav_Kendaraan'));

  Finder navbarBeranda() =>
      find.byKey(const ValueKey('admin_bottom_nav_Beranda'));

  Widget host(AdminVehicleState vehicleState) => AdminDashboardStateScope(
    state: AdminDashboardState(),
    child: AdminNotificationStateScope(
      state: AdminNotificationState(),
      child: AdminVehicleStateScope(
        state: vehicleState,
        child: AdminLoanStateScope(
          state: AdminLoanState(),
          child: AdminAuthStateScope(
            state: AdminAuthState()..signIn(),
            child: const MaterialApp(home: AdminShellPage()),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'kendaraan Admin berubah menjadi Tersedia saat tabnya dibuka lagi',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Server masih menyimpan kendaraan sebagai sedang dipinjam.
      fakeAdminVehicles(const [dipinjam]);

      final AdminVehicleState state = AdminVehicleState(
        vehicles: dummyAdminVehicles,
      );
      addTearDown(state.dispose);

      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await tester.tap(navbarKendaraan());
      await tester.pumpAndSettle();

      expect(find.byType(AdminVehiclePage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('admin_vehicle_card_M001')),
        findsOneWidget,
      );
      expect(find.text('Digunakan'), findsOneWidget);

      // Perjalanan selesai di server: kendaraan kembali ke pool.
      fakeAdminVehicles(const [kembali]);

      await tester.tap(navbarBeranda());
      await tester.pumpAndSettle();

      await tester.tap(navbarKendaraan());
      await tester.pumpAndSettle();

      // Status terbaru harus langsung tampil di card.
      expect(find.text('Tersedia'), findsOneWidget);
      expect(find.text('Digunakan'), findsNothing);
      expect(state.byCode('M001')!.status, VehicleStatus.tersedia);
    },
  );

  testWidgets(
    'halaman Kendaraan Admin bisa dimuat ulang dengan tarik ke bawah',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      fakeAdminVehicles(const [dipinjam]);

      final AdminVehicleState state = AdminVehicleState(
        vehicles: const [dipinjam],
      );
      addTearDown(state.dispose);

      await tester.pumpWidget(
        AdminDashboardStateScope(
          state: AdminDashboardState(),
          child: AdminVehicleStateScope(
            state: state,
            child: AdminLoanStateScope(
              state: AdminLoanState(),
              child: const MaterialApp(home: AdminVehiclePage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.text('Digunakan'), findsOneWidget);

      fakeAdminVehicles(const [kembali]);

      await tester.fling(
        find.byKey(const ValueKey('admin_vehicle_card_M001')),
        const Offset(0, 320),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('Tersedia'), findsOneWidget);
    },
  );
}
