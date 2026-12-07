import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/app_shell_page.dart';
import 'package:flutter_application_plnmobile/pages/vehicle_list_page.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';
import 'package:flutter_application_plnmobile/widgets/vehicle_card.dart';

import 'helpers/fake_data_services.dart';

/// Memastikan status kendaraan ikut berubah otomatis setelah user selesai
/// meminjam, tanpa harus menutup aplikasi atau refresh manual.
///
/// Halaman Kendaraan hidup di dalam `IndexedStack` milik [AppShellPage],
/// jadi `initState` hanya jalan sekali. Kalau status tidak dimuat ulang saat
/// tabnya dibuka, kendaraan yang sudah kembali ke pool akan tetap tampil
/// sebagai "Digunakan".
void main() {
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);

  tearDown(resetFakeVehicles);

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

  Finder navbar(String tab) => find.byKey(ValueKey('app_bottom_nav_$tab'));

  /// Label status pada card kendaraan saja.
  ///
  /// Filter bar juga punya tombol "Tersedia", jadi pencarian dibatasi ke
  /// dalam card supaya tidak salah hitung.
  Finder statusDiCard(String label) =>
      find.descendant(of: find.byType(VehicleCard), matching: find.text(label));

  testWidgets(
    'kendaraan berubah menjadi Tersedia saat tab Kendaraan dibuka lagi',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Server masih menyimpan kendaraan sebagai sedang dipinjam.
      fakeVehicles(const [dipinjam]);

      final LoanState loanState = LoanState()
        ..activeLoanForTest = const UserLoan(
          kdPeminjaman: 'PJM-TEST',
          vehicle: dipinjam,
          borrowerName: 'Budi Santoso',
          borrowerPhone: '087999999999',
          startDate: '21 Sep 2026',
          startTime: '09.00',
          returnDate: '21 Sep 2026',
          returnTime: '15.00',
          destination: 'Bala Desa Gkreeg',
          status: UserLoanStatus.berjalan,
        );

      await tester.pumpWidget(
        LoanStateScope(
          state: loanState,
          child: NotificationStateScope(
            state: NotificationState(),
            child: const MaterialApp(home: AppShellPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navbar('kendaraan'));
      await tester.pumpAndSettle();

      expect(find.byType(VehicleListPage), findsOneWidget);
      expect(statusDiCard('Digunakan'), findsOneWidget);

      // Perjalanan selesai di server: kendaraan kembali ke pool.
      fakeVehicles(const [kembali]);
      loanState.completeTrip();
      loanState.activeLoanForTest = null;

      // Pindah tab dulu supaya perpindahan berikutnya terbaca sebagai
      // "tab baru aktif", bukan tab yang sama.
      await tester.tap(navbar('beranda'));
      await tester.pumpAndSettle();

      await tester.tap(navbar('kendaraan'));
      await tester.pumpAndSettle();

      // Status terbaru harus langsung tampil tanpa perlu refresh manual.
      expect(statusDiCard('Tersedia'), findsOneWidget);
      expect(statusDiCard('Digunakan'), findsNothing);
    },
  );

  testWidgets('halaman Kendaraan bisa dimuat ulang dengan tarik ke bawah', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    fakeVehicles(const [dipinjam]);

    await tester.pumpWidget(
      LoanStateScope(
        state: LoanState(),
        child: const MaterialApp(home: VehicleListPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(statusDiCard('Digunakan'), findsOneWidget);

    fakeVehicles(const [kembali]);

    await tester.fling(find.text('M001'), const Offset(0, 320), 1000);
    await tester.pumpAndSettle();

    expect(statusDiCard('Tersedia'), findsOneWidget);
  });

  testWidgets(
    'data dummy kendaraan bawaan tetap dipakai kalau fake tidak diubah',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: const MaterialApp(home: VehicleListPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(VehicleCard), findsNWidgets(dummyVehicles.length));
      expect(tester.takeException(), isNull);
    },
  );
}
