import '../models/admin_dashboard.dart';
import '../models/vehicle.dart';
import '../models/vehicle_loan.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Sumber data peminjaman untuk halaman Admin.
///
/// Dipakai [AdminLoanState] supaya daftar, detail, dan approval admin
/// semuanya membaca dan menulis lewat satu tempat.
abstract class AdminLoanService {
  Future<DataResult<List<VehicleLoan>>> loadLoans();

  /// Menyetujui peminjaman. [driverId] wajib untuk kendaraan roda empat.
  Future<DataResult<String>> approve(String kdPeminjaman, {String? driverId});

  /// Menolak peminjaman.
  Future<DataResult<String>> reject(String kdPeminjaman, {String? catatan});

  /// Menandai peminjaman selesai dan mengembalikan kendaraan ke pool.
  Future<DataResult<String>> complete(String kdPeminjaman);

  /// Menentukan driver untuk mobil yang menunggu persetujuan.
  Future<DataResult<String>> assignDriver(String kdPeminjaman, String kdDriver);
}

/// Implementasi [AdminLoanService] yang membaca dan menulis `dt_peminjaman`.
class ApiAdminLoanService implements AdminLoanService {
  ApiAdminLoanService({ApiClient? client, this.requireVehicleLoader})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Daftar kendaraan yang sudah dimuat di halaman lain.
  ///
  /// Backend hanya mengirim kode dan plat kendaraan. Supaya tidak perlu
  /// request kedua, halaman bisa menyuntikkan daftar kendaraan yang sudah
  /// ada (mis. dari halaman Daftar Kendaraan) agar foto dan kapasitas tetap
  /// sama seperti di halaman kendaraan.
  final List<Vehicle>? requireVehicleLoader;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static AdminLoanService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static AdminLoanService create({List<Vehicle>? vehicles}) =>
      testFactory?.call() ??
      ApiAdminLoanService(requireVehicleLoader: vehicles);

  @override
  Future<DataResult<List<VehicleLoan>>> loadLoans() async {
    try {
      final Map<String, dynamic> body = await _client.get('peminjaman.php');

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data peminjaman tidak terbaca.');
      }

      final items = <VehicleLoan>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          items.add(_parse(item));
        }
      }

      return items.isEmpty
          ? const DataResult.empty()
          : DataResult.success(items);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String>> approve(String kdPeminjaman, {String? driverId}) =>
      _action(kdPeminjaman, 'approve', driverId: driverId);

  @override
  Future<DataResult<String>> reject(String kdPeminjaman, {String? catatan}) =>
      _action(kdPeminjaman, 'reject', catatan: catatan);

  @override
  Future<DataResult<String>> complete(String kdPeminjaman) =>
      _action(kdPeminjaman, 'complete');

  @override
  Future<DataResult<String>> assignDriver(
    String kdPeminjaman,
    String kdDriver,
  ) => _action(kdPeminjaman, 'driver', driverId: kdDriver);

  Future<DataResult<String>> _action(
    String kdPeminjaman,
    String action, {
    String? driverId,
    String? catatan,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.put(
        'peminjaman.php',
        body: {
          'kd_peminjaman': kdPeminjaman,
          'action': action,
          if (driverId != null && driverId.isNotEmpty) 'kd_driver': driverId,
          if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
        },
      );

      final message = body['message'];
      return DataResult.success(
        message is String && message.isNotEmpty ? message : 'Berhasil.',
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  VehicleLoan _parse(Map<String, dynamic> json) {
    final code = _teks(json['kd_kendaraan'], '-');
    final type = '${json['vehicleType'] ?? 'mobil'}' == 'motor'
        ? VehicleType.motor
        : VehicleType.mobil;

    return VehicleLoan(
      id: _teks(json['kd_peminjaman'], '-'),
      vehicle: _cariKendaraan(
        code,
        type,
        _teks(json['vehicleName'], '-'),
        _teks(json['plateNumber'], '-'),
      ),
      borrowerName: _teks(json['borrowerName'], '-'),
      borrowerPhone: _teks(json['borrowerPhone'], '-'),
      startDate: _teks(json['startDate'], '-'),
      startTime: _teks(json['startTime'], '-'),
      returnDate: _teks(json['returnDate'], '-'),
      returnTime: _teks(json['returnTime'], '-'),
      destination: _teks(json['tujuan'], '-'),
      status: _parseStatus(json['status'], kode: json['status_kode']),
      driverId: _teks(json['kd_driver'], '').isEmpty ? null : _teks(json['kd_driver'], ''),
      driverName: _teks(json['driverName'], '').isEmpty ? null : _teks(json['driverName'], ''),
      driverPhone: _teks(json['driverPhone'], '').isEmpty ? null : _teks(json['driverPhone'], ''),
    );
  }

  /// Memakai kendaraan yang sudah dimuat kalau ada, supaya foto dan
  /// kapasitas tetap sama seperti di halaman lain.
  Vehicle _cariKendaraan(
    String code,
    VehicleType type,
    String name,
    String plate,
  ) {
    final list = requireVehicleLoader;
    if (list != null) {
      for (final vehicle in list) {
        if (vehicle.code == code) {
          return vehicle;
        }
      }
    }

    return Vehicle(
      name: name,
      code: code,
      plateNumber: plate,
      type: type,
      status: VehicleStatus.tersedia,
      imageAsset: type == VehicleType.mobil
          ? 'assets/img/mobil.png'
          : 'assets/img/motor.jpeg',
    );
  }

  static AdminLoanStatus _parseStatus(Object? raw, {Object? kode}) {
    final label = '${raw ?? ''}'.trim().toLowerCase();
    if (label == 'disetujui' || label == 'dipinjam') {
      return AdminLoanStatus.disetujui;
    }
    if (label == 'selesai') {
      return AdminLoanStatus.selesai;
    }
    if (label == 'ditolak') {
      return AdminLoanStatus.ditolak;
    }
    return switch ('${kode ?? ''}'.trim().toUpperCase()) {
      'D' => AdminLoanStatus.disetujui,
      'S' => AdminLoanStatus.selesai,
      'T' || 'R' => AdminLoanStatus.ditolak,
      _ => AdminLoanStatus.menunggu,
    };
  }

  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    return text.isEmpty || text == 'null' ? fallback : text;
  }
}
