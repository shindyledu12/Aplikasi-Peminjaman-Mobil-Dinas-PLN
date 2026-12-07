import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_plnmobile/models/driver_task.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_trip_confirm_page.dart';
import 'package:flutter_application_plnmobile/pages/trip_detail_page.dart';

void main() {
  group('Role User - TripDetailPage Tombol Selesaikan Perjalanan', () {
    testWidgets('Mobil dalam perjalanan: tombol selesaikan perjalanan tidak ada, hanya lihat detail rute', (tester) async {
      const mobilVehicle = Vehicle(
        name: 'Toyota Innova',
        code: 'M001',
        plateNumber: 'AA 1234 BB',
        type: VehicleType.mobil,
        status: VehicleStatus.digunakan,
        imageAsset: '',
      );

      final loanMobil = UserLoan(
        kdPeminjaman: 'PJM-MOBIL-1',
        vehicle: mobilVehicle,
        borrowerName: 'User Mobil',
        borrowerPhone: '08123456789',
        startDate: '2026-11-04',
        startTime: '08:00',
        returnDate: '2026-11-04',
        returnTime: '17:00',
        destination: 'Semarang',
        status: UserLoanStatus.berjalan,
        kdDriver: 'DRV01',
        driverName: 'Driver Joko',
        driverPhone: '08123456780',
        jarakKm: 75.0,
        trip: const UserTrip(
          id: 'PRJ-MBL',
          status: 'BERANGKAT',
          kmAwal: 15000.0,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TripDetailPage(loan: loanMobil),
        ),
      );
      await tester.pumpAndSettle();

      // Tombol Selesai Perjalanan tidak boleh ada untuk mobil
      expect(find.text('Selesai Perjalanan'), findsNothing);
      // Tombol Lihat detail rute harus ada
      expect(find.text('Lihat detail rute'), findsOneWidget);
    });

    testWidgets('Motor dalam perjalanan: tombol selesaikan perjalanan tetap ada', (tester) async {
      const motorVehicle = Vehicle(
        name: 'Honda Vario',
        code: 'MTR01',
        plateNumber: 'AA 9999 XX',
        type: VehicleType.motor,
        status: VehicleStatus.digunakan,
        imageAsset: '',
      );

      const loanMotor = UserLoan(
        kdPeminjaman: 'PJM-MOTOR-1',
        vehicle: motorVehicle,
        borrowerName: 'User Motor',
        borrowerPhone: '08123456789',
        startDate: '2026-11-04',
        startTime: '08:00',
        returnDate: '2026-11-04',
        returnTime: '17:00',
        destination: 'Magelang Kota',
        status: UserLoanStatus.berjalan,
        jarakKm: 12.0,
        trip: UserTrip(
          id: 'PRJ-MTR',
          status: 'BERANGKAT',
          kmAwal: 5000.0,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: TripDetailPage(loan: loanMotor),
        ),
      );
      await tester.pumpAndSettle();

      // Tombol Selesai Perjalanan harus ada untuk motor
      expect(find.text('Selesai Perjalanan'), findsOneWidget);
      expect(find.text('Lihat detail rute'), findsOneWidget);
    });
  });

  group('Role Driver - DriverTripConfirmPage Total Kilometer', () {
    testWidgets('Odometer awal dan akhir dihapus, cukup total kilometer sesuai perkiraan jarak', (tester) async {
      const task = DriverTask(
        kdPeminjaman: 'PJM-DRV-1',
        borrowerName: 'Budi Santoso',
        borrowerPhone: '08123456789',
        vehicleCode: 'M001',
        vehicleName: 'Toyota Avanza',
        plateNumber: 'AA 1234 BB',
        vehicleType: VehicleType.mobil,
        kdDriver: 'DRV01',
        driverName: 'Driver Joko',
        startDate: '2026-11-04',
        startTime: '08:00',
        returnDate: '2026-11-04',
        returnTime: '17:00',
        tujuan: 'Klaten',
        keperluan: 'Dinas',
        jumlahPenumpang: 3,
        status: 'Dalam Perjalanan',
        statusKode: LoanStatusKode.disetujui,
        jarakKm: 48.96,
        perjalanan: DriverTrip(
          kdPerjalanan: 'PRJ-DRV-1',
          status: TripStatus.berjalan,
          kmAwal: 10000.0,
          tanggalBerangkat: '2026-11-04',
          jamBerangkat: '08:00',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: DriverTripConfirmPage(task: task),
        ),
      );
      await tester.pumpAndSettle();

      // Odometer Awal dan Akhir tidak boleh ada
      expect(find.text('Odometer Awal'), findsNothing);
      expect(find.text('Odometer Akhir'), findsNothing);

      // Total Kilometer harus ada dan sesuai perkiraan jarak (49.0 km)
      expect(find.text('Total Kilometer'), findsOneWidget);
      expect(find.text('49.0 km'), findsOneWidget);
    });
  });
}
