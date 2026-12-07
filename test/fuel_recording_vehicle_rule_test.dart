import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/queue_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_completion_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_detail_page.dart';
import 'package:flutter_application_plnmobile/pages/user_pengisian_page.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_data_services.dart';

void main() {
  setUpAll(() => ApiAuthService.testFactory = FakeAuthService.new);
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);
  tearDownAll(() => ApiAuthService.testFactory = null);

  const Vehicle motorVehicle = Vehicle(
    name: 'Honda Beat',
    code: 'MTR-001',
    plateNumber: 'AB 1234 XX',
    type: VehicleType.motor,
    status: VehicleStatus.digunakan,
    imageAsset: '',
    energyType: VehicleEnergyType.bbm,
    fuelType: VehicleFuelType.pertalite,
  );

  const Vehicle mobilVehicle = Vehicle(
    name: 'Toyota Innova',
    code: 'MBL-001',
    plateNumber: 'AB 5678 YY',
    type: VehicleType.mobil,
    status: VehicleStatus.digunakan,
    imageAsset: '',
    energyType: VehicleEnergyType.bbm,
    fuelType: VehicleFuelType.pertamax,
  );

  final UserLoan loanMotorBerjalan = UserLoan(
    kdPeminjaman: 'PJM-MTR-001',
    vehicle: motorVehicle,
    borrowerName: 'Peminjam Motor',
    borrowerPhone: '08123456789',
    startDate: '2026-11-16',
    startTime: '08:00',
    returnDate: '2026-11-16',
    returnTime: '17:00',
    destination: 'Kantor Cabang',
    status: UserLoanStatus.berjalan,
    jarakKm: 25.0,
    trip: const UserTrip(
      id: 'PRJ-MTR-1',
      status: 'BERANGKAT',
      kmAwal: 1000.0,
    ),
  );

  final UserLoan loanMobilBerjalan = UserLoan(
    kdPeminjaman: 'PJM-MBL-001',
    vehicle: mobilVehicle,
    borrowerName: 'Peminjam Mobil',
    borrowerPhone: '08123456789',
    startDate: '2026-11-16',
    startTime: '08:00',
    returnDate: '2026-11-16',
    returnTime: '17:00',
    destination: 'Kantor Pusat',
    status: UserLoanStatus.berjalan,
    kdDriver: 'DRV-001',
    driverName: 'Driver Budi',
    driverPhone: '08123456780',
    jarakKm: 60.0,
    trip: const UserTrip(
      id: 'PRJ-MBL-1',
      status: 'BERANGKAT',
      kmAwal: 25000.0,
    ),
  );

  final UserLoan loanMotorMenunggu = UserLoan(
    kdPeminjaman: 'PJM-MTR-002',
    vehicle: motorVehicle,
    borrowerName: 'Peminjam Motor',
    borrowerPhone: '08123456789',
    startDate: '2026-11-16',
    startTime: '08:00',
    returnDate: '2026-11-16',
    returnTime: '17:00',
    destination: 'Kantor Cabang',
    status: UserLoanStatus.menunggu,
    jarakKm: 15.0,
  );

  group('Aturan Peminjaman Motor vs Mobil', () {
    testWidgets('Motor selesai: tombol "Selesaikan Peminjaman" muncul, tidak perlu unggah struk', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TripCompletionPage(loan: loanMotorBerjalan),
        ),
      );
      await tester.pumpAndSettle();

      // Memastikan tombol bertuliskan 'Selesaikan Peminjaman' untuk motor
      expect(find.text('Selesaikan Peminjaman'), findsOneWidget);

      // Memastikan instruksi penutupan perjalanan mandiri tanpa struk
      expect(find.text('Dikerjakan Sendiri Tanpa Driver'), findsOneWidget);
      expect(find.textContaining('Perjalanan ini memakai motor tanpa driver'), findsOneWidget);

      // Memastikan tidak ada kolom upload foto struk wajib
      expect(find.text('Foto struk wajib diunggah'), findsNothing);
      expect(find.text('Upload foto struk'), findsNothing);
    });

    testWidgets('Mobil trip detail: tombol Selesai Perjalanan tidak ada, hanya lihat rute', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TripDetailPage(loan: loanMobilBerjalan),
        ),
      );
      await tester.pumpAndSettle();

      // Peminjaman mobil tidak menampilkan tombol selesai kepada user peminjam
      expect(find.text('Selesai Perjalanan'), findsNothing);
      expect(find.text('Lihat detail rute'), findsOneWidget);
    });

    testWidgets('Motor trip detail: tombol Selesai Perjalanan ada untuk user peminjam', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TripDetailPage(loan: loanMotorBerjalan),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Selesai Perjalanan'), findsOneWidget);
      expect(find.text('Lihat detail rute'), findsOneWidget);
    });

    testWidgets('UserPengisianPage: membedakan jenis kendaraan secara otomatis', (tester) async {
      // 1. Jika dibuka dengan mobil: menampilkan informasi bahwa pencatatan BBM/listrik tanggung jawab driver
      await tester.pumpWidget(
        MaterialApp(
          home: UserPengisianPage(loan: loanMobilBerjalan),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peminjaman Mobil'), findsOneWidget);
      expect(
        find.textContaining('Pencatatan BBM/listrik untuk kendaraan mobil merupakan tanggung jawab driver'),
        findsOneWidget,
      );
      // Form input liter/kWh disembunyikan
      expect(find.text('Informasi Kendaraan'), findsNothing);
    });

    testWidgets('UserPengisianPage: motor menampilkan form input BBM', (tester) async {
      final authState = AuthState()..signIn(kdUser: 'USR-001');

      await tester.pumpWidget(
        AuthStateScope(
          state: authState,
          child: MaterialApp(
            home: UserPengisianPage(loan: loanMotorMenunggu),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Form pengisian BBM tampil untuk motor
      expect(find.text('Informasi Kendaraan'), findsOneWidget);
      expect(find.text('Jenis Pengajuan'), findsOneWidget);
      expect(find.text('BBM'), findsOneWidget);
      expect(find.text('Daya Listrik'), findsOneWidget);
    });

    testWidgets('QueuePage: motor disetujui menampilkan tombol "Mulai Perjalanan" yang dapat ditekan user sendiri', (tester) async {
      final loanMotorBelumMulai = UserLoan(
        kdPeminjaman: 'PJM-MTR-BELUM',
        vehicle: motorVehicle,
        borrowerName: 'Peminjam Motor',
        borrowerPhone: '08123456789',
        startDate: '2026-11-16',
        startTime: '08:00',
        returnDate: '2026-11-16',
        returnTime: '17:00',
        destination: 'Kantor Cabang',
        status: UserLoanStatus.berjalan,
        jarakKm: 15.0,
      );

      fakeUserLoan(loanMotorBelumMulai);
      addTearDown(resetFakeUserLoan);

      final loanState = LoanState()..activeLoanForTest = loanMotorBelumMulai;

      await tester.pumpWidget(
        LoanStateScope(
          state: loanState,
          child: const MaterialApp(
            home: Scaffold(body: QueuePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'), findsOneWidget);
    });

    testWidgets('QueuePage: motor dalam perjalanan menampilkan tombol "Selesai Perjalanan" yang dapat ditekan user sendiri', (tester) async {
      fakeUserLoan(loanMotorBerjalan);
      addTearDown(resetFakeUserLoan);

      final loanState = LoanState()..activeLoanForTest = loanMotorBerjalan;

      await tester.pumpWidget(
        LoanStateScope(
          state: loanState,
          child: const MaterialApp(
            home: Scaffold(body: QueuePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ElevatedButton, 'Selesai Perjalanan'), findsOneWidget);
      expect(find.text('Detail Perjalanan'), findsOneWidget);
    });

    testWidgets('QueuePage: mobil belum mulai menampilkan "Menunggu Driver Memulai"', (tester) async {
      final loanMobilBelumMulai = UserLoan(
        kdPeminjaman: 'PJM-MBL-BELUM',
        vehicle: mobilVehicle,
        borrowerName: 'Peminjam Mobil',
        borrowerPhone: '08123456789',
        startDate: '2026-11-16',
        startTime: '08:00',
        returnDate: '2026-11-16',
        returnTime: '17:00',
        destination: 'Kantor Cabang',
        status: UserLoanStatus.berjalan,
        kdDriver: 'DRV01',
        driverName: 'Driver Budi',
        jarakKm: 15.0,
      );

      fakeUserLoan(loanMobilBelumMulai);
      addTearDown(resetFakeUserLoan);

      final loanState = LoanState()..activeLoanForTest = loanMobilBelumMulai;

      await tester.pumpWidget(
        LoanStateScope(
          state: loanState,
          child: const MaterialApp(
            home: Scaffold(body: QueuePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Menunggu Driver Memulai'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Mulai Perjalanan'), findsNothing);
    });
  });
}
