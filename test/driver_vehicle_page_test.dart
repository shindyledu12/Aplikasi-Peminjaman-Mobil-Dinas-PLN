import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_vehicle_page.dart';
import 'package:flutter_application_plnmobile/pages/vehicle_detail_page.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';

class _FakeDriverVehicleService implements DriverVehicleService {
  _FakeDriverVehicleService(this.vehicles);

  final List<Vehicle> vehicles;

  @override
  Future<DataResult<List<Vehicle>>> loadMyVehicles({String? kdDriver}) async {
    return DataResult.success(vehicles);
  }
}

AuthState _authDriver() => AuthState()
  ..pulihkanSesi(<String, dynamic>{
    'tipe': 'driver',
    'kd_user': 'DRV001',
    'role': '3',
    'kd_driver': 'A001',
    'profil': <String, dynamic>{'name': 'Joko'},
  });

void main() {
  tearDown(() {
    ApiDriverVehicleService.testFactory = null;
  });

  Widget buildTestableWidget(List<Vehicle> dummyVehicles) {
    ApiDriverVehicleService.testFactory =
        () => _FakeDriverVehicleService(dummyVehicles);

    return AuthStateScope(
      state: _authDriver(),
      child: DriverTaskStateScope(
        state: DriverTaskState(),
        child: const MaterialApp(
          home: DriverVehiclePage(),
        ),
      ),
    );
  }

  testWidgets(
    'DriverVehiclePage menampilkan mobil milik driver dan tidak ada tab motor',
    (WidgetTester tester) async {
      final dummyVehicles = <Vehicle>[
        const Vehicle(
          name: 'Toyota Avanza',
          code: '111',
          plateNumber: 'AA 123 BB',
          type: VehicleType.mobil,
          status: VehicleStatus.tersedia,
          imageAsset: 'assets/img/mobil.png',
          capacity: 7,
          energyType: VehicleEnergyType.bbm,
          fuelType: VehicleFuelType.pertamax,
        ),
        const Vehicle(
          name: 'BMW Seri 3',
          code: '222',
          plateNumber: 'AA 999 HAH',
          type: VehicleType.mobil,
          status: VehicleStatus.digunakan,
          imageAsset: 'assets/img/mobil.png',
          capacity: 5,
          energyType: VehicleEnergyType.bbm,
          fuelType: VehicleFuelType.pertamax,
        ),
        // Motor tidak boleh tampil sama sekali
        const Vehicle(
          name: 'Motor Listrik Alva',
          code: 'MT01',
          plateNumber: 'B 334 CC',
          type: VehicleType.motor,
          status: VehicleStatus.tersedia,
          imageAsset: 'assets/img/motor.jpeg',
          capacity: 2,
          energyType: VehicleEnergyType.listrik,
          fuelType: VehicleFuelType.pertamax,
        ),
      ];

      await tester.pumpWidget(buildTestableWidget(dummyVehicles));
      await tester.pumpAndSettle();

      // Judul halaman
      expect(find.text('Kendaraan Saya'), findsOneWidget);

      // Tab Motor dan Mobil tidak boleh ada
      expect(find.text('Motor'), findsNothing);
      expect(find.text('Motor Listrik Alva'), findsNothing);

      // Mobil driver tampil
      expect(find.text('Toyota Avanza'), findsOneWidget);
      expect(find.text('BMW Seri 3'), findsOneWidget);
      expect(find.text('AA 123 BB'), findsOneWidget);
      expect(find.text('AA 999 HAH'), findsOneWidget);

      // Mengetuk kartu mobil membuka detail kendaraan
      await tester.tap(find.text('Toyota Avanza'));
      await tester.pumpAndSettle();

      expect(find.byType(VehicleDetailPage), findsOneWidget);
    },
  );

  testWidgets(
    'DriverVehiclePage menampilkan empty state saat belum ada kendaraan',
    (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget(<Vehicle>[]));
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Kendaraan'), findsOneWidget);
      expect(
        find.text(
          'Kendaraan dinas yang ditugaskan kepada Anda akan muncul di sini.',
        ),
        findsOneWidget,
      );
    },
  );
}
