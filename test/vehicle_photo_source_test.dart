// Pengujian pemilihan sumber gambar foto kendaraan.
//
// Kolom `dt_kendaraan.foto` diisi server apa adanya, jadi nilainya bisa
// berupa jalur relatif di server (misalnya `asset/images/kendaraan/x.jpg`,
// nilai nyata di database M003), nama berkas, atau URL penuh. Nilai seperti
// itu tidak boleh dibuka lewat `Image.file`: di web widget itu membuat
// seluruh halaman merah, persis yang terjadi di "Daftar Kendaraan Dinas".
// Jalur server harus dimuat lewat `Image.network`, dan hanya berkas lokal
// di aplikasi asli yang berhak memakai `Image.file`.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/vehicle_list_page.dart';
import 'package:flutter_application_plnmobile/services/api_vehicle_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/utils/api_config.dart';
import 'package:flutter_application_plnmobile/widgets/vehicle_photo.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(backgroundColor: Colors.white, body: child),
);

/// Foto yang dipakai [VehiclePhoto] di dalam kartu.
Image _foto(WidgetTester tester) => tester.widget<Image>(
  find.descendant(of: find.byType(VehiclePhoto), matching: find.byType(Image)),
);

/// Daftar kendaraan palsu: mengembalikan isi yang sudah disiapkan test.
class _DaftarKendaraanServer implements VehicleService {
  _DaftarKendaraanServer(this.kendaraan);

  final List<Vehicle> kendaraan;

  @override
  Future<DataResult<List<Vehicle>>> loadVehicles({
    VehicleStatus? status,
    int limit = 200,
  }) async => DataResult.success(kendaraan);

  @override
  Future<DataResult<Vehicle>> createVehicle(Vehicle vehicle) async =>
      DataResult.success(vehicle);

  @override
  Future<DataResult<Vehicle>> updateVehicle(Vehicle vehicle) async =>
      DataResult.success(vehicle);

  @override
  Future<DataResult<String>> deleteVehicle(String code) async =>
      DataResult.success('Kendaraan berhasil dihapus.');
}

void main() {
  final Vehicle dasar = dummyVehicles.first;

  group('ApiConfig.urlFotoKendaraan', () {
    test('data dummy belum punya foto', () {
      expect(dasar.photoPath, isNull);
    });

    test('URL penuh dipakai apa adanya', () {
      expect(
        ApiConfig.urlFotoKendaraan('http://localhost/x.jpg'),
        'http://localhost/x.jpg',
      );
      expect(
        ApiConfig.urlFotoKendaraan('https://cdn.pln.co.id/x.jpg'),
        'https://cdn.pln.co.id/x.jpg',
      );
    });

    test('jalur relatif panel admin dijangkarkan di root panel admin', () {
      // Panel admin `modin` menulis `foto` sebagai jalur relatif terhadap
      // root aplikasinya sendiri, jadi harus dibuka lewat `/modin`.
      expect(
        ApiConfig.urlFotoKendaraan('asset/images/kendaraan/x.jpg'),
        'http://${ApiConfig.host}${ApiConfig.adminPanelPath}'
        '/asset/images/kendaraan/x.jpg',
      );
    });

    test('jalur mutlak di server dijangkarkan di host backend', () {
      expect(
        ApiConfig.urlFotoKendaraan('/flutterpln_api/uploads/x.jpg'),
        'http://${ApiConfig.host}/flutterpln_api/uploads/x.jpg',
      );
    });

    test('nama berkas tanpa folder diarahkan ke folder unggahan', () {
      expect(
        ApiConfig.urlFotoKendaraan('bukti_20261013_abc.jpg'),
        '${ApiConfig.uploadsUrl}/bukti_20261013_abc.jpg',
      );
    });

    test('nilai kosong tidak menghasilkan alamat apa pun', () {
      expect(ApiConfig.urlFotoKendaraan(''), '');
      expect(ApiConfig.urlFotoKendaraan('   '), '');
    });
  });

  group('ApiVehicleService.parseVehicle', () {
    test('fallback foto kendaraan mengikuti jenis kendaraan dari database', () {
      // Kendaraan dari `kendaraan.php` tanpa foto tidak boleh memakai gambar
      // bawaan mobil untuk semua jenis: motor harus memakai gambar motor.
      final motor = ApiVehicleService.parseVehicle(<String, dynamic>{
        'code': 'KDM-001',
        'type': 'motor',
        'status': 'tersedia',
      });

      expect(motor, isNotNull);
      expect(motor!.type, VehicleType.motor);
      expect(motor.imageAsset, 'assets/img/motor.jpeg');

      final mobil = ApiVehicleService.parseVehicle(<String, dynamic>{
        'code': 'KDN-001',
        'type': 'mobil',
        'status': 'tersedia',
      });

      expect(mobil, isNotNull);
      expect(mobil!.type, VehicleType.mobil);
      expect(mobil.imageAsset, 'assets/img/mobil.png');
    });

    test('mampu membaca format langsung dari database modin (snake_case)', () {
      final vMobil = ApiVehicleService.parseVehicle(<String, dynamic>{
        'kd_kendaraan': 'M004',
        'nama': 'Avanza',
        'plat_no': 'AA 123 BB',
        'jenis': 'J001',
        'nama_jenis': 'Mobil ',
        'status_kendaraan': 'A',
        'kapasitas': 7,
        'foto': 'asset/images/kendaraan/7d3c04e5b47eb0b3dd375abb8de6ca19.png',
      });

      expect(vMobil, isNotNull);
      expect(vMobil!.code, 'M004');
      expect(vMobil.name, 'Avanza');
      expect(vMobil.plateNumber, 'AA 123 BB');
      expect(vMobil.type, VehicleType.mobil);
      expect(vMobil.status, VehicleStatus.tersedia);
      expect(vMobil.capacity, 7);

      final vMotor = ApiVehicleService.parseVehicle(<String, dynamic>{
        'kd_kendaraan': 'MT01',
        'nama': 'Alva N3',
        'plat_no': 'B 334 CC',
        'jenis': 'K001',
        'nama_jenis': 'Motor',
        'status_kendaraan': 'A',
      });

      expect(vMotor, isNotNull);
      expect(vMotor!.code, 'MT01');
      expect(vMotor.name, 'Alva N3');
      expect(vMotor.type, VehicleType.motor);
      expect(vMotor.status, VehicleStatus.tersedia);
      expect(vMotor.energyType, VehicleEnergyType.listrik);
    });
  });

  group('VehiclePhoto memilih sumber gambar yang benar', () {
    testWidgets('tanpa foto: gambar asset bawaan', (tester) async {
      await tester.pumpWidget(_host(VehiclePhoto(vehicle: dasar)));

      expect(_foto(tester).image, isA<AssetImage>());
    });

    testWidgets('jalur relatif di server dimuat sebagai gambar jaringan', (
      tester,
    ) async {
      // Nilai nyata dari kolom `dt_kendaraan.foto` (kendaraan M003).
      final vehicle = dasar.copyWith(
        photoPath:
            'asset/images/kendaraan/1b8fa2a6c63f31b8cff6d20ca90c50b1.jpg',
      );

      await tester.pumpWidget(_host(VehiclePhoto(vehicle: vehicle)));

      final Image image = _foto(tester);
      expect(image.image, isA<NetworkImage>());
      expect(
        (image.image as NetworkImage).url,
        'http://${ApiConfig.host}${ApiConfig.adminPanelPath}/asset/'
        'images/kendaraan/1b8fa2a6c63f31b8cff6d20ca90c50b1.jpg',
        reason: 'jalur server diubah jadi URL penuh, bukan dibuka Image.file',
      );
    });

    testWidgets('nama berkas diarahkan ke folder unggahan', (tester) async {
      final vehicle = dasar.copyWith(photoPath: 'bukti_20261013_abc.jpg');

      await tester.pumpWidget(_host(VehiclePhoto(vehicle: vehicle)));

      final Image image = _foto(tester);
      expect(image.image, isA<NetworkImage>());
      expect(
        (image.image as NetworkImage).url,
        '${ApiConfig.uploadsUrl}/bukti_20261013_abc.jpg',
      );
    });

    testWidgets('URL penuh dipakai apa adanya', (tester) async {
      final vehicle = dasar.copyWith(
        photoPath: 'http://localhost/flutterpln_api/uploads/x.jpg',
      );

      await tester.pumpWidget(_host(VehiclePhoto(vehicle: vehicle)));

      expect(
        (_foto(tester).image as NetworkImage).url,
        'http://localhost/flutterpln_api/uploads/x.jpg',
      );
    });

    testWidgets('berkas lokal aplikasi asli tetap dibuka lewat Image.file', (
      tester,
    ) async {
      final vehicle = dasar.copyWith(
        photoPath: '/data/user/0/id.pln.mobile/app_flutter/vehicle_1.jpg',
      );

      await tester.pumpWidget(_host(VehiclePhoto(vehicle: vehicle)));

      expect(_foto(tester).image, isA<FileImage>());
    });
  });

  group('Daftar Kendaraan Dinas', () {
    testWidgets('kendaraan bers foto server tidak membuat halaman merah', (
      tester,
    ) async {
      // Meniru kendaraan M003 yang `foto`-nya berisi jalur relatif server.
      final Vehicle bersFoto = dasar.copyWith(
        name: 'Pajero Sport',
        code: 'M002',
        photoPath:
            'asset/images/kendaraan/1b8fa2a6c63f31b8cff6d20ca90c50b1.jpg',
      );

      await tester.pumpWidget(
        _host(
          VehicleListPage(
            service: _DaftarKendaraanServer(<Vehicle>[dasar, bersFoto]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text(dasar.name), findsOneWidget);
      expect(find.text(bersFoto.name), findsOneWidget);

      final List<Image> semuaFoto = tester
          .widgetList<Image>(find.byType(Image))
          .toList();
      expect(semuaFoto, hasLength(2), reason: 'satu foto untuk tiap kartu');

      final List<ImageProvider> sumber = semuaFoto
          .map((Image gambar) => gambar.image)
          .toList();

      expect(
        sumber.whereType<AssetImage>(),
        hasLength(1),
        reason: 'kendaraan tanpa foto tetap memakai gambar bawaan',
      );

      expect(
        sumber.whereType<NetworkImage>(),
        hasLength(1),
        reason:
            'foto dari server memakai Image.network; inilah yang membuat '
            'Image.file crash di Chrome',
      );
      expect(
        sumber.whereType<NetworkImage>().single.url,
        'http://${ApiConfig.host}${ApiConfig.adminPanelPath}'
        '/asset/images/kendaraan/1b8fa2a6c63f31b8cff6d20ca90c50b1.jpg',
        reason: 'foto panel admin dibuka lewat root `/modin`',
      );
    });
  });
}
