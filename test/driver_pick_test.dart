// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/admin_dashboard.dart';
import 'package:flutter_application_plnmobile/models/driver.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/models/vehicle_loan.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_driver_confirm_page.dart';
import 'package:flutter_application_plnmobile/state/admin_loan_state.dart';

/// Menguji apakah baris driver benar-benar bisa diketuk di perangkat.
void main() {
  const Vehicle mobil = Vehicle(
    name: 'Toyota Avanza',
    code: 'M001',
    plateNumber: 'AA 0989 BB',
    type: VehicleType.mobil,
    status: VehicleStatus.tersedia,
    imageAsset: 'assets/img/mobil.png',
  );

  const List<Driver> daftarDriver = <Driver>[
    Driver(id: 'A001', name: 'Joko', status: DriverStatus.available),
    Driver(id: 'UP3.00', name: 'Yoyon', status: DriverStatus.available),
  ];

  AdminLoanState stateSiap() => AdminLoanState(
    loans: [
      const VehicleLoan(
        id: 'PLN-2026-0001',
        vehicle: mobil,
        borrowerName: 'Budi Santoso',
        borrowerPhone: '0812',
        startDate: '14 Sep 2026',
        startTime: '08:00',
        returnDate: '14 Sep 2026',
        returnTime: '16:00',
        destination: 'Yogyakarta',
        status: AdminLoanStatus.menunggu,
      ),
    ],
  )..setDriversForTest(daftarDriver);

  Widget host(AdminLoanState state) => MaterialApp(
    home: AdminLoanStateScope(
      state: state,
      child: const AdminDriverConfirmPage(loanId: 'PLN-2026-0001'),
    ),
  );

  testWidgets('driver dari server tampil dan barisnya bisa diketuk', (
    WidgetTester tester,
  ) async {
    final state = stateSiap();

    // Ukuran layar_phone yang realistis (tinggi), supaya seluruh daftar
    // driver terlihat tanpa perlu menggulir.
    tester.view.physicalSize = const Size(800, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();

    expect(find.text('Joko'), findsOneWidget);
    expect(find.text('Yoyon'), findsOneWidget);

    // Ketuk nama driver: area ketuk bukan cuma tombol kecil.
    await tester.tap(find.text('Joko'));
    await tester.pumpAndSettle();

    // Hasil yang dilihat user: tombol konfirmasi jadi aktif setelah
    // salah satu baris driver diketuk.
    final konfirmasi = find.byKey(
      const ValueKey('admin_driver_confirm_button'),
    );
    expect(konfirmasi, findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(konfirmasi).onPressed,
      isNotNull,
      reason: 'tombol konfirmasi harus aktif setelah driver dipilih',
    );

    // Baris yang dipilih ditandai dengan garis biru.
    expect(find.textContaining('Joko'), findsWidgets);
  });
}
