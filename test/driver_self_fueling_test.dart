import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/fueling_request.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_home_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_self_fueling_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_vehicle_page.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/api_fueling_request_service.dart';
import 'package:flutter_application_plnmobile/services/api_reference_service.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';
import 'package:flutter_application_plnmobile/widgets/driver_ui.dart';

import 'helpers/fake_driver_data.dart';

class _FakeReferenceService implements ReferenceService {
  const _FakeReferenceService();

  @override
  Future<DataResult<EnergyReference>> load() async {
    return const DataResult.success(
      EnergyReference(
        bbm: <BbmOption>[
          BbmOption(kode: 'BBM001', nama: 'PERTAMAX', harga: 13000),
          BbmOption(kode: 'BBM002', nama: 'PERTALITE', harga: 10000),
          BbmOption(kode: 'BBM003', nama: 'SOLAR', harga: 6800),
        ],
        tarif: <TarifListrikOption>[],
      ),
    );
  }
}

class _FakeDriverVehicleService implements DriverVehicleService {
  const _FakeDriverVehicleService(this.vehicles);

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
    'kd_driver': FakeDriverData.kdDriver,
    'profil': <String, dynamic>{'name': 'Joko', 'no_telp': '08123456789'},
  });

const Vehicle _mobilAvanza = Vehicle(
  code: 'M001',
  name: 'Toyota Avanza',
  plateNumber: 'B 1234 PLN',
  type: VehicleType.mobil,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/mobil.png',
  capacity: 7,
  energyType: VehicleEnergyType.bbm,
  fuelType: VehicleFuelType.pertamax,
);

void main() {
  setUp(() {
    ApiReferenceService.testFactory = () => const _FakeReferenceService();
    ApiFuelingRequestService.testFactory = () => const FakeFuelingRequestService();
    ApiDriverVehicleService.testFactory =
        () => const _FakeDriverVehicleService(<Vehicle>[_mobilAvanza]);
  });

  tearDown(() {
    ApiReferenceService.testFactory = null;
    ApiFuelingRequestService.testFactory = null;
    ApiDriverVehicleService.testFactory = null;
  });

  Widget buildApp(Widget child, {DriverTaskState? taskState}) {
    final state = taskState ?? DriverTaskState();
    return AuthStateScope(
      state: _authDriver(),
      child: NotificationStateScope(
        state: NotificationState(),
        child: DriverTaskStateScope(
          state: state,
          child: MaterialApp(
            home: child,
          ),
        ),
      ),
    );
  }

  group('Pengisian BBM Mandiri Driver', () {
    test('FillingRequest.isMandiri mendeteksi pengisian tanpa penugasan admin', () {
      const mandiri = FillingRequest(
        kdPengisian: 'TRX001',
        kdPeminjaman: '',
        kdKendaraan: 'M001',
        kdDriver: 'A001',
        energi: EnergyKind.bbm,
        status: FillingRequestStatus.menunggu,
      );
      expect(mandiri.isMandiri, isTrue);

      const denganTugas = FillingRequest(
        kdPengisian: 'TRX002',
        kdPeminjaman: 'PJM202610160001',
        kdKendaraan: 'M001',
        kdDriver: 'A001',
        energi: EnergyKind.bbm,
        status: FillingRequestStatus.menunggu,
      );
      expect(denganTugas.isMandiri, isFalse);
    });

    testWidgets('DriverHomePage menampilkan kartu aksi Pengisian BBM Mandiri', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildApp(const DriverHomePage()));
      await tester.pumpAndSettle();

      expect(find.text('Pengisian BBM Mandiri'), findsOneWidget);
      expect(
        find.text('Isi BBM kendaraan dinas tanpa menunggu penugasan Admin'),
        findsOneWidget,
      );

      // Tap kartu aksi mandiri
      await tester.tap(find.text('Pengisian BBM Mandiri'));
      await tester.pumpAndSettle();

      // Memastikan navigasi ke DriverSelfFuelingPage berhasil
      expect(find.byType(DriverSelfFuelingPage), findsOneWidget);
      expect(find.text('Pengisian BBM Mandiri'), findsWidgets);
    });

    testWidgets('DriverVehiclePage menampilkan tombol Isi BBM Mandiri pada mobil', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildApp(const DriverVehiclePage()));
      await tester.pumpAndSettle();

      expect(find.text('Kendaraan Saya'), findsOneWidget);
      expect(find.text('Toyota Avanza'), findsOneWidget);
      expect(find.text('Isi BBM Mandiri'), findsOneWidget);

      // Tap tombol Isi BBM Mandiri
      await tester.tap(find.text('Isi BBM Mandiri'));
      await tester.pumpAndSettle();

      // Memastikan navigasi ke DriverSelfFuelingPage dengan mobil terpilih
      expect(find.byType(DriverSelfFuelingPage), findsOneWidget);
      expect(find.text('Toyota Avanza'), findsOneWidget);
    });

    testWidgets('DriverSelfFuelingPage menghitung total biaya otomatis dari liter dan harga BBM', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildApp(const DriverSelfFuelingPage(initialVehicle: _mobilAvanza)),
      );
      await tester.pumpAndSettle();

      // Detail kendaraan
      expect(find.text('Toyota Avanza'), findsOneWidget);
      expect(find.text('B 1234 PLN'), findsOneWidget);

      // Masukkan jumlah liter: 20
      final literInput = find.byType(TextFormField).first;
      await tester.enterText(literInput, '20');
      await tester.pumpAndSettle();

      // Harga Pertamax 13.000 * 20 = Rp 260.000
      expect(find.text('Rp 260.000'), findsOneWidget);

      // Gunakan preset chip +10 L
      await tester.tap(find.text('+10 L'));
      await tester.pumpAndSettle();

      // 20 + 10 = 30 L -> 30 * 13.000 = Rp 390.000
      expect(find.text('Rp 390.000'), findsOneWidget);
    });

    testWidgets('DriverSelfFuelingPage memvalidasi foto bukti sebelum mengirim', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildApp(const DriverSelfFuelingPage(initialVehicle: _mobilAvanza)),
      );
      await tester.pumpAndSettle();

      // Masukkan liter
      final literInput = find.byType(TextFormField).first;
      await tester.enterText(literInput, '15');
      await tester.pumpAndSettle();

      // Coba kirim tanpa foto
      await tester.scrollUntilVisible(
        find.byType(DriverPrimaryButton),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byType(DriverPrimaryButton));
      await tester.pumpAndSettle();

      // Harus menampilkan pesan error validasi foto
      expect(
        find.text('Foto struk atau bukti indikator BBM wajib diunggah.'),
        findsOneWidget,
      );
    });

    testWidgets('submitSelfServiceFueling pada DriverTaskState menyimpan data mandiri', (
      WidgetTester tester,
    ) async {
      final state = DriverTaskState();
      state.setForTest(kdDriver: 'A001');

      final hasil = await state.submitSelfServiceFueling(
        kdKendaraan: 'M001',
        kdBbm: 'BBM001',
        liter: 25.0,
        km: 45000,
        catatan: 'Pengisian rutin',
        foto: 'foto_bukti.jpg',
        hargaPerLiter: 13000,
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data?.kdDriver, equals('A001'));
      expect(hasil.data?.kdKendaraan, equals('M001'));
      expect(hasil.data?.liter, equals(25.0));
      expect(hasil.data?.isMandiri, isTrue);
    });
  });
}
