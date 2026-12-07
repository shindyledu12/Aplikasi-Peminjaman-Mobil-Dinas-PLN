import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/admin_dashboard.dart';
import 'package:flutter_application_plnmobile/models/recent_activity.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/models/vehicle_loan.dart';
import 'package:flutter_application_plnmobile/pages/recent_activity_page.dart';
import 'package:flutter_application_plnmobile/services/api_admin_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_recent_activity_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/state/admin_loan_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';

class _FakeAdminLoanService implements AdminLoanService {
  @override
  Future<DataResult<List<VehicleLoan>>> loadLoans() async =>
      const DataResult.success([]);

  @override
  Future<DataResult<String>> approve(String loanId, {String? driverId}) async =>
      const DataResult.success('Disetujui');

  @override
  Future<DataResult<String>> reject(String loanId, {String? catatan}) async =>
      const DataResult.success('Ditolak');

  @override
  Future<DataResult<String>> assignDriver(String loanId, String driverId) async =>
      const DataResult.success('Driver ditetapkan');

  @override
  Future<DataResult<String>> complete(String kdPeminjaman) async =>
      const DataResult.success('Selesai');
}

void main() {
  group('Otomatis Tolak Peminjam Lain untuk Kendaraan yang Sama Saat Disetujui', () {
    const vehicleAvanza = Vehicle(
      name: 'Toyota Avanza',
      code: 'KDN-001',
      plateNumber: 'AB 123 XX',
      type: VehicleType.mobil,
      status: VehicleStatus.tersedia,
      imageAsset: 'assets/img/mobil.png',
    );

    const vehicleInnova = Vehicle(
      name: 'Toyota Innova',
      code: 'KDN-002',
      plateNumber: 'AB 456 YY',
      type: VehicleType.mobil,
      status: VehicleStatus.tersedia,
      imageAsset: 'assets/img/mobil.png',
    );

    test('saat peminjam 1 disetujui, peminjam 2 dengan kendaraan sama otomatis ditolak', () async {
      final loan1 = const VehicleLoan(
        id: 'LOAN-001',
        vehicle: vehicleAvanza,
        borrowerName: 'User 1',
        borrowerPhone: '08123456789',
        startDate: '14 Sep 2026',
        startTime: '08:00',
        returnDate: '14 Sep 2026',
        returnTime: '16:00',
        destination: 'Kantor Cabang',
        status: AdminLoanStatus.menunggu,
      );

      final loan2 = const VehicleLoan(
        id: 'LOAN-002',
        vehicle: vehicleAvanza, // Kendaraan sama
        borrowerName: 'User 2',
        borrowerPhone: '08987654321',
        startDate: '14 Sep 2026',
        startTime: '09:00',
        returnDate: '14 Sep 2026',
        returnTime: '17:00',
        destination: 'PLN Gardu Induk',
        status: AdminLoanStatus.menunggu,
      );

      final loanDifferentVehicle = const VehicleLoan(
        id: 'LOAN-003',
        vehicle: vehicleInnova, // Kendaraan berbeda
        borrowerName: 'User 3',
        borrowerPhone: '08111222333',
        startDate: '14 Sep 2026',
        startTime: '08:00',
        returnDate: '14 Sep 2026',
        returnTime: '16:00',
        destination: 'Lokasi Lain',
        status: AdminLoanStatus.menunggu,
      );

      final state = AdminLoanState(
        loans: [loan1, loan2, loanDifferentVehicle],
        service: _FakeAdminLoanService(),
      );

      // Admin menyetujui loan1 (kendaraan Avanza)
      final error = await state.approve('LOAN-001', driverId: 'DRV-001');

      expect(error, isNull);
      // loan1 menjadi disetujui
      expect(state.byId('LOAN-001')?.status, AdminLoanStatus.disetujui);
      // loan2 otomatis menjadi ditolak karena kendaraan sama
      expect(state.byId('LOAN-002')?.status, AdminLoanStatus.ditolak);
      // loan3 tetap menunggu karena kendaraan berbeda
      expect(state.byId('LOAN-003')?.status, AdminLoanStatus.menunggu);
    });
  });

  group('Urutan Aktivitas Terakhir: Yang Aktif di Atas, Yang Selesai di Bawah', () {
    test('ApiRecentActivityService loadLatest mengurutkan yang aktif di atas dan selesai di bawah', () async {
      final groups = [
        const RecentActivityGroup(
          title: 'Hari ini, 13 Oct 2026',
          items: [
            RecentActivity(
              id: 'PJM-001',
              vehicleName: 'Avanza Selesai',
              dateTime: '13 Oct 2026, 10:00',
              status: RecentActivityStatus.selesai,
            ),
            RecentActivity(
              id: 'PJM-002',
              vehicleName: 'Innova Aktif',
              dateTime: '13 Oct 2026, 08:00',
              status: RecentActivityStatus.disetujui,
            ),
            RecentActivity(
              id: 'PJM-003',
              vehicleName: 'Xenia Menunggu',
              dateTime: '13 Oct 2026, 07:00',
              status: RecentActivityStatus.menunggu,
            ),
          ],
        ),
      ];

      final service = _FakeRecentActivityService(groups);
      final hasil = await service.loadLatest(max: 10);

      expect(hasil.isSuccess, isTrue);
      final items = hasil.data!;
      expect(items, hasLength(3));

      // Yang aktif (disetujui & menunggu) harus berada di paling atas
      expect(items[0].status, RecentActivityStatus.disetujui);
      expect(items[0].vehicleName, 'Innova Aktif');

      expect(items[1].status, RecentActivityStatus.menunggu);
      expect(items[1].vehicleName, 'Xenia Menunggu');

      // Yang sudah selesai harus berada di bawah
      expect(items[2].status, RecentActivityStatus.selesai);
      expect(items[2].vehicleName, 'Avanza Selesai');
    });

    testWidgets('RecentActivityPage merender peminjaman aktif di atas peminjaman yang sudah selesai', (tester) async {
      const activeLoan = RecentActivity(
        id: 'PJM-AKTIF',
        vehicleName: 'Mobil Dinas Aktif',
        dateTime: '13 Oct 2026, 08:00',
        status: RecentActivityStatus.disetujui,
      );

      const completedLoan = RecentActivity(
        id: 'PJM-SELESAI',
        vehicleName: 'Mobil Dinas Selesai',
        dateTime: '13 Oct 2026, 12:00',
        status: RecentActivityStatus.selesai,
      );

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: const MaterialApp(
            home: RecentActivityPage(
              groups: [
                RecentActivityGroup(
                  title: 'Hari ini, 13 Oct 2026',
                  // Sengaja diberikan yang selesai duluan di raw list
                  items: [completedLoan, activeLoan],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final aktifPos = tester.getTopLeft(find.text('Mobil Dinas Aktif')).dy;
      final selesaiPos = tester.getTopLeft(find.text('Mobil Dinas Selesai')).dy;

      // Mobil dinas aktif harus berada lebih ke atas (posisi Y lebih kecil) dibanding yang selesai
      expect(aktifPos, lessThan(selesaiPos));
    });
  });
}

class _FakeRecentActivityService extends ApiRecentActivityService {
  _FakeRecentActivityService(this._groups) : super(client: ApiClient());

  final List<RecentActivityGroup> _groups;

  @override
  Future<DataResult<List<RecentActivityGroup>>> load({int limit = 500}) async {
    return DataResult.success(_groups);
  }
}
