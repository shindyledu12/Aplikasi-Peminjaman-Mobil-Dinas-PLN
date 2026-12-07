import 'dart:io';

import '../models/vehicle.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Service kendaraan yang membaca dari backend PHP.
/// Kontrak sumber data kendaraan, supaya halaman bisa memakai implementasi
/// API maupun data dummy lewat satu tipe yang sama.
abstract class VehicleService {
  Future<DataResult<List<Vehicle>>> loadVehicles({
    VehicleStatus? status,
    int limit,
  });

  /// Menambah kendaraan baru ke server.
  ///
  /// Mengembalikan [Vehicle] yang tersimpan, atau pesan error.
  Future<DataResult<Vehicle>> createVehicle(Vehicle vehicle);

  /// Mengubah data kendaraan yang sudah ada.
  Future<DataResult<Vehicle>> updateVehicle(Vehicle vehicle);

  /// Menghapus kendaraan dari server.
  Future<DataResult<String>> deleteVehicle(String code);
}

class ApiVehicleService implements VehicleService {
  ApiVehicleService({ApiClient? client}) : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory
  /// ini supaya halaman tidak memanggil HTTP sungguhan.
  static VehicleService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static VehicleService create() => testFactory?.call() ?? ApiVehicleService();

  /// Hanya untuk widget test: service yang dipakai halaman Admin.
  ///
  /// Dipisah dari [testFactory] karena halaman user dan Admin memakai data
  /// dummy yang berbeda, jadi satu factory tidak bisa melayani keduanya.
  static VehicleService Function()? adminTestFactory;

  /// Membuat service untuk halaman Admin.
  static VehicleService createForAdmin() =>
      adminTestFactory?.call() ?? create();

  final ApiClient _client;

  /// Mengambil daftar kendaraan.
  ///
  /// [status] boleh diisi `VehicleStatus` untuk memfilter di server.
  @override
  Future<DataResult<List<Vehicle>>> loadVehicles({
    VehicleStatus? status,
    int limit = 200,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'kendaraan.php',
        query: {
          if (status != null) 'status_kendaraan': _kodeStatus(status),
          'limit': limit,
        },
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data kendaraan tidak terbaca.');
      }

      final vehicles = <Vehicle>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          final vehicle = parseVehicle(item);
          if (vehicle != null) {
            vehicles.add(vehicle);
          }
        }
      }

      return vehicles.isEmpty
          ? const DataResult.empty()
          : DataResult.success(vehicles);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengambil satu kendaraan berdasarkan kodenya.
  Future<DataResult<Vehicle>> loadVehicle(String code) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'kendaraan.php',
        query: {'kd_kendaraan': code},
      );

      final data = body['data'];
      if (data is! List ||
          data.isEmpty ||
          data.first is! Map<String, dynamic>) {
        return const DataResult.error('Kendaraan tidak ditemukan.');
      }

      final vehicle = parseVehicle(data.first as Map<String, dynamic>);
      return vehicle == null
          ? const DataResult.error('Data kendaraan tidak terbaca.')
          : DataResult.success(vehicle);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<Vehicle>> createVehicle(Vehicle vehicle) async {
    try {
      final Map<String, dynamic> body = await _client.post(
        'kendaraan.php',
        body: _bodyKendaraan(vehicle, sertakanKode: false),
      );

      final data = body['data'];
      final kode = data is Map<String, dynamic>
          ? '${data['kd_kendaraan'] ?? ''}'.trim()
          : '';

      // Server membuat kodenya sendiri kalau tidak dikirim, jadiVehiclenya
      // disalin dengan kode baru supaya state lokal sama dengan server.
      return DataResult.success(
        vehicle.copyWith(code: kode.isEmpty ? vehicle.code : kode),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<Vehicle>> updateVehicle(Vehicle vehicle) async {
    if (vehicle.code.isEmpty) {
      return const DataResult.error('Kode kendaraan tidak boleh kosong.');
    }

    try {
      await _client.put(
        'kendaraan.php',
        body: _bodyKendaraan(vehicle, sertakanKode: true),
      );
      return DataResult.success(vehicle);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String>> deleteVehicle(String code) async {
    try {
      final Map<String, dynamic> body = await _client.delete(
        'kendaraan.php',
        body: {'kd_kendaraan': code},
      );

      final message = body['message'];
      return DataResult.success(
        message is String && message.isNotEmpty
            ? message
            : 'Kendaraan berhasil dihapus.',
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Menerjemahkan [Vehicle] menjadi body JSON untuk backend.
  static Map<String, dynamic> _bodyKendaraan(
    Vehicle vehicle, {
    required bool sertakanKode,
  }) => {
    if (sertakanKode) 'kd_kendaraan': vehicle.code,
    'nama': vehicle.name,
    'merek': vehicle.name.split(' ').first,
    'plateNumber': vehicle.plateNumber,
    'status': _namaStatus(vehicle.status),
    'fuelType': _namaBbm(vehicle.fuelType),
    'capacity': vehicle.capacity,
    // Foto masih disimpan lokal di perangkat, jadi yang dikirim hanya
    // nama file-nya supaya tidak kosong di database.
    'imageUrl': vehicle.photoPath?.split(Platform.pathSeparator).last,
  };

  /// Enum Flutter -> nama yang dipahami backend.
  static String _namaStatus(VehicleStatus status) => switch (status) {
    VehicleStatus.tersedia => 'tersedia',
    VehicleStatus.digunakan => 'digunakan',
    VehicleStatus.perawatan => 'perawatan',
  };

  static String _namaBbm(VehicleFuelType fuel) => switch (fuel) {
    VehicleFuelType.pertalite => 'pertalite',
    VehicleFuelType.pertamax => 'pertamax',
    VehicleFuelType.pertamaxTurbo => 'pertamax_turbo',
    VehicleFuelType.dexlite => 'dexlite',
    VehicleFuelType.solar => 'solar',
  };

  /// Kolom `status_kendaraan` di database `modin` memakai kode satu huruf.
  static String _kodeStatus(VehicleStatus status) => switch (status) {
    VehicleStatus.tersedia => 'A',
    VehicleStatus.digunakan => 'W',
    VehicleStatus.perawatan => 'M',
  };

  /// Mengubah satu baris `kendaraan.php` menjadi [Vehicle].
  ///
  /// Dipakai juga oleh [ApiDriverVehicleService] supaya bentuk bacaan
  /// kendaraan di seluruh aplikasi hanya ada di satu tempat.
  static Vehicle? parseVehicle(Map<String, dynamic> json) {
    final code = '${json['code'] ?? json['kd_kendaraan'] ?? ''}'.trim();
    if (code.isEmpty) {
      return null;
    }

    final imageUrl = '${json['imageUrl'] ?? json['foto'] ?? ''}'.trim();
    final name = '${json['name'] ?? json['nama'] ?? json['merek'] ?? '-'}';
    final plateNumber = '${json['plateNumber'] ?? json['plat_no'] ?? '-'}';

    final rawType = '${json['type'] ?? json['jenis_kendaraan'] ?? json['nama_jenis'] ?? json['jenis'] ?? ''}'.toLowerCase();
    final isMotor = rawType.contains('motor') || rawType == 'k001';
    final type = isMotor ? VehicleType.motor : VehicleType.mobil;

    final rawStatus = '${json['status'] ?? json['status_kendaraan'] ?? 'tersedia'}'.toLowerCase();
    final status = switch (rawStatus) {
      'digunakan' || 'dipakai' || 'd' || 'p' || 'w' => VehicleStatus.digunakan,
      'perawatan' || 'maintenance' || 'm' => VehicleStatus.perawatan,
      _ => VehicleStatus.tersedia,
    };

    final rawCapacity = json['capacity'] ?? json['kapasitas'];
    final capacity = rawCapacity == null ? null : int.tryParse('$rawCapacity');

    final rawEnergy = '${json['energyType'] ?? ''}'.toLowerCase();
    final rawBbm = '${json['jenis_bbm'] ?? json['fuelType'] ?? ''}'.toLowerCase();
    final isElectric = rawEnergy == 'listrik' ||
        rawBbm.contains('listrik') ||
        rawBbm.contains('ev') ||
        (rawBbm.isEmpty && name.toLowerCase().contains('alva'));
    final energyType = isElectric ? VehicleEnergyType.listrik : VehicleEnergyType.bbm;

    final fuelType = switch (rawBbm) {
      _ when rawBbm.contains('pertal') => VehicleFuelType.pertalite,
      _ when rawBbm.contains('turbo') => VehicleFuelType.pertamaxTurbo,
      _ when rawBbm.contains('solar') => VehicleFuelType.solar,
      _ when rawBbm.contains('dex') => VehicleFuelType.dexlite,
      _ => VehicleFuelType.pertamax,
    };

    return Vehicle(
      name: name,
      code: code,
      plateNumber: plateNumber,
      type: type,
      status: status,
      imageAsset: type == VehicleType.motor
          ? 'assets/img/motor.jpeg'
          : 'assets/img/mobil.png',
      photoPath: imageUrl.isEmpty ? null : imageUrl,
      capacity: capacity,
      energyType: energyType,
      fuelType: fuelType,
    );
  }
}
