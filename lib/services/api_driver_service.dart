import '../models/driver.dart';
import '../models/user_loan.dart';
import '../models/vehicle.dart';
import 'api_client.dart';
import 'api_user_loan_service.dart';
import 'api_vehicle_service.dart';
import 'data_result.dart';

/// Kontrak sumber data driver.
abstract class DriverService {
  Future<DataResult<List<Driver>>> loadDrivers({bool hanyaTersedia});

  /// Data driver yang sedang login.
  ///
  /// Dicari dari `dt_driver` memakai [kdDriver]. Hasil kosong berarti akun
  /// ini belum ditautkan ke baris driver mana pun, bukan error.
  Future<DataResult<Driver?>> loadMyProfile({String? kdDriver});

  /// Menentukan kode driver ([kdDriver]) milik akun yang sedang login.
  ///
  /// Urutan sumbernya, dari yang paling tepercaya:
  /// 1. [kdDriver] dari respons login, kalau backend mengirimnya. Ini
  ///    bersumber dari `dt_user.kd_driver` dan jadi rujukan utama.
  /// 2. Backend dicari lewat `driver.php?kd_user=...`. Dipakai kalau backend
  ///    sudah memfilter baris driver milik akun tersebut.
  /// 3. Pencocokan dua identitas sekaligus: [nama] dan [noTelp] akun
  ///    dibandingkan dengan `dt_driver`. Ini cadangan untuk backend yang
  ///    belum mengirim `kd_driver`.
  ///
  /// Setiap langkah hanya dipakai kalau langkah sebelumnya tidak berhasil.
  /// Kalau pada langkah mana pun ditemukan lebih dari satu kandidat, hasilnya
  /// kosong - aplikasi lebih baik menampilkan "Akun Belum Terhubung"
  /// daripada menampilkan tugas milik driver yang salah.
  Future<DataResult<String>> resolveMyDriverCode({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  });

  /// Tugas/perjalanan yang ditugaskan ke driver ini.
  ///
  /// Sumbernya `dt_peminjaman` yang barisnya punya `kd_driver` milik driver
  /// ini, jadi hanya tugas miliknya sendiri yang dikembalikan.
  Future<DataResult<List<UserLoan>>> loadMyTasks({String? kdDriver});
}

/// Service data driver yang membaca `dt_driver` dan `dt_peminjaman`.
class ApiDriverService implements DriverService {
  ApiDriverService({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static DriverService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static DriverService create() => testFactory?.call() ?? ApiDriverService();

  @override
  Future<DataResult<List<Driver>>> loadDrivers({
    bool hanyaTersedia = false,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'driver.php',
        query: {if (hanyaTersedia) 'status_driver': 'A'},
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data driver tidak terbaca.');
      }

      final drivers = <Driver>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          drivers.add(_parse(item));
        }
      }

      return drivers.isEmpty
          ? const DataResult.empty()
          : DataResult.success(drivers);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<Driver?>> loadMyProfile({String? kdDriver}) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      // Akun Driver belum ditautkan ke `dt_driver`. Bukan error: halaman
      // tetap boleh tampil, hanya data driver yang tidak ada.
      return const DataResult<Driver?>.empty();
    }

    final DataResult<List<Driver>> semua = await loadDrivers();

    if (semua.isError) {
      return DataResult<Driver?>.error(
        semua.errorMessage ?? 'Gagal memuat data driver.',
      );
    }

    for (final driver in semua.data ?? const <Driver>[]) {
      if (driver.id == kode) {
        return DataResult<Driver?>.success(driver);
      }
    }

    return const DataResult<Driver?>.empty();
  }

  @override
  Future<DataResult<String>> resolveMyDriverCode({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  }) async {
    // Sumber paling tepercaya: `dt_user.kd_driver` yang dikirim backend
    // bersama data login.
    final String dariLogin = (kdDriver ?? '').trim();
    if (dariLogin.isNotEmpty) {
      return DataResult.success(dariLogin);
    }

    final String akun = (kdUser ?? '').trim();

    // Cadangan pertama: backend dicari berdasarkan akun yang sedang login.
    if (akun.isNotEmpty) {
      final DataResult<List<Map<String, dynamic>>> hasilFilter =
          await _ambilDriver(query: {'kd_user': akun});

      if (hasilFilter.isError) {
        return DataResult.error(
          hasilFilter.errorMessage ?? 'Gagal memuat data driver.',
        );
      }

      final List<Map<String, dynamic>> baris = hasilFilter.data ?? const [];

      // Backend sudah memfilter dengan benar: tepat satu driver.
      if (baris.length == 1) {
        final String kode = '${baris.first['id'] ?? ''}'.trim();
        if (kode.isNotEmpty) {
          return DataResult.success(kode);
        }
      }

      // Lebih dari satu berarti backend belum memfilter. Jangan ambil yang
      // pertama; lanjut ke pencocokan identitas yang lebih ketat.
    }

    // Cadangan kedua: cocokkan nama DAN nomor telepon akun dengan
    // `dt_driver`. Dua identitas ini dipakai bersama supaya driver dengan
    // nama sama tidak tertukar.
    final String namaAkun = (nama ?? '').trim().toLowerCase();
    final String telpAkun = (noTelp ?? '').trim();
    if (namaAkun.isEmpty || telpAkun.isEmpty) {
      return const DataResult.empty();
    }

    final DataResult<List<Map<String, dynamic>>> semua = await _ambilDriver();

    if (semua.isError) {
      return DataResult.error(
        semua.errorMessage ?? 'Gagal memuat data driver.',
      );
    }

    final List<String> kandidat = <String>[];
    for (final Map<String, dynamic> baris in semua.data ?? const []) {
      final String namaDriver = '${baris['nama'] ?? ''}'.trim().toLowerCase();
      final String telpDriver = '${baris['no_telp'] ?? ''}'.trim();
      final String kode = '${baris['id'] ?? ''}'.trim();

      if (kode.isEmpty) {
        continue;
      }
      if (namaDriver == namaAkun && telpDriver == telpAkun) {
        kandidat.add(kode);
      }
    }

    // Tepat satu kandidat berarti aman. Selain itu aplikasi menolak menebak.
    if (kandidat.length == 1) {
      return DataResult.success(kandidat.first);
    }

    return const DataResult.empty();
  }

  /// Mengambil baris `dt_driver` dari backend.
  Future<DataResult<List<Map<String, dynamic>>>> _ambilDriver({
    Map<String, dynamic>? query,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'driver.php',
        query: query,
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data driver tidak terbaca.');
      }

      final List<Map<String, dynamic>> baris = <Map<String, dynamic>>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          baris.add(item);
        }
      }

      return DataResult.success(baris);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<List<UserLoan>>> loadMyTasks({String? kdDriver}) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      return const DataResult.empty();
    }

    final DataResult<List<UserLoan>> semua = await ApiUserLoanService()
        .loadLoans();

    if (semua.isError) {
      return DataResult<List<UserLoan>>.error(
        semua.errorMessage ?? 'Gagal memuat tugas.',
      );
    }

    // `UserLoan` tidak membawa `kd_driver`, jadi penyaringan memakai nama
    // driver yang tersimpan pada baris peminjaman tersebut. Nama diambil
    // dari `dt_driver` supaya tidak ada tebakan.
    final String? nama = await _namaDriver(kode);

    final List<UserLoan> tugas = <UserLoan>[
      for (final loan in semua.data ?? const <UserLoan>[])
        if (nama != null &&
            loan.driverName != null &&
            loan.driverName!.trim().toLowerCase() == nama)
          loan,
    ];

    // Yang belum selesai saja: tugas yang sudah selesai pindah ke Riwayat.
    tugas.removeWhere((UserLoan loan) => loan.status == UserLoanStatus.selesai);

    return tugas.isEmpty ? const DataResult.empty() : DataResult.success(tugas);
  }

  Future<String?> _namaDriver(String kdDriver) async {
    final DataResult<Driver?> profil = await loadMyProfile(kdDriver: kdDriver);
    final String? nama = profil.data?.name;
    if (nama == null || nama.trim().isEmpty) {
      return null;
    }
    return nama.trim().toLowerCase();
  }

  static Driver _parse(Map<String, dynamic> json) => Driver(
    id: _teks(json['id']),
    name: _teks(json['nama'], '-'),
    status: '${json['status'] ?? ''}' == 'Tersedia'
        ? DriverStatus.available
        : DriverStatus.busy,
    phone: _teks(json['no_telp'], ''),
    address: _teks(json['alamat'], ''),
  );
}

/// Kendaraan yang sedang ditugaskan ke driver, dibaca dari `dt_kendaraan`.
///
/// Dipakai halaman "Kendaraan Saya".
abstract class DriverVehicleService {
  Future<DataResult<List<Vehicle>>> loadMyVehicles({String? kdDriver});
}

class ApiDriverVehicleService implements DriverVehicleService {
  ApiDriverVehicleService({ApiClient? client})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  static DriverVehicleService Function()? testFactory;

  static DriverVehicleService create() =>
      testFactory?.call() ?? ApiDriverVehicleService();

  @override
  Future<DataResult<List<Vehicle>>> loadMyVehicles({String? kdDriver}) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      return const DataResult.empty();
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        'kendaraan.php',
        query: {'kd_driver': kode},
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data kendaraan tidak terbaca.');
      }

      final List<Map<String, dynamic>> rows = data
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);

      // Server `10.4.70.31` mengembalikan semua kendaraan dengan `driver`
      // berisi `{nama, no_telp}` tanpa `id`/`kd_driver`, sehingga perlu
      // dicocokkan dengan identitas driver dari `driver.php`.
      final bool perluIdentitasDriver = rows.any((item) {
        final driver = item['driver'];
        final String kodeItem = driver is Map<String, dynamic>
            ? '${driver['id'] ?? driver['kd_driver'] ?? ''}'.trim()
            : '${item['kd_driver'] ?? driver ?? ''}'.trim();
        return kodeItem.isEmpty;
      });

      Map<String, dynamic>? infoDriver;
      if (perluIdentitasDriver) {
        infoDriver = await _cariInfoDriver(kode);
      }

      final String namaDriver = _teks(infoDriver?['nama']).toLowerCase();
      final String telpDriver = _teks(infoDriver?['no_telp']);
      final String kdKendaraanDriver = _teks(infoDriver?['kd_kendaraan']);

      final List<Vehicle> kendaraan = <Vehicle>[];
      for (final item in rows) {
        final Vehicle? vehicle = ApiVehicleService.parseVehicle(item);
        if (vehicle == null) {
          continue;
        }

        final driver = item['driver'];
        final String kodeDriver = driver is Map<String, dynamic>
            ? '${driver['id'] ?? driver['kd_driver'] ?? ''}'.trim()
            : '${item['kd_driver'] ?? driver ?? ''}'.trim();

        if (kodeDriver.isNotEmpty) {
          if (kodeDriver != kode) {
            continue;
          }
          kendaraan.add(vehicle);
          continue;
        }

        if (driver is Map<String, dynamic>) {
          final String namaItem = _teks(driver['nama']).toLowerCase();
          final String telpItem = _teks(driver['no_telp']);
          final bool cocokNama =
              namaDriver.isNotEmpty && namaItem == namaDriver;
          final bool cocokTelp =
              telpDriver.isEmpty ||
              telpItem.isEmpty ||
              telpItem == telpDriver;
          final bool cocokKodeKendaraan =
              kdKendaraanDriver.isNotEmpty &&
              vehicle.code == kdKendaraanDriver;

          if ((cocokNama && cocokTelp) || cocokKodeKendaraan) {
            kendaraan.add(vehicle);
          }
          continue;
        }

        if (kdKendaraanDriver.isNotEmpty &&
            vehicle.code == kdKendaraanDriver) {
          kendaraan.add(vehicle);
        }
      }

      return kendaraan.isEmpty
          ? const DataResult.empty()
          : DataResult.success(kendaraan);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  Future<Map<String, dynamic>?> _cariInfoDriver(String kdDriver) async {
    try {
      final Map<String, dynamic> body = await _client.get('driver.php');
      final data = body['data'];
      if (data is! List) {
        return null;
      }
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          final id = _teks(item['id'] ?? item['kd_driver']);
          if (id == kdDriver) {
            return item;
          }
        }
      }
    } catch (_) {
      // Abaikan bila endpoint driver.php tidak tersedia pada skenario test.
    }
    return null;
  }
}

String _teks(Object? value, [String fallback = '']) {
  final text = '$value'.trim();
  if (text.isEmpty || text == 'null') {
    return fallback;
  }
  return text;
}
