import '../models/driver_task.dart';
import '../models/vehicle.dart';
import 'api_client.dart';
import 'data_result.dart';

export 'data_result.dart';

/// Kontrak sumber data tugas Driver.
///
/// Semua operasi memfilter `kd_driver` dengan driver yang sedang login,
/// sehingga Driver tidak pernah menerima penugasan milik driver lain.
abstract class DriverTaskService {
  /// Penugasan milik [kdDriver] saja, dari yang terbaru.
  Future<DataResult<List<DriverTask>>> loadMyTasks({String? kdDriver});

  /// Satu penugasan berdasarkan nomor peminjaman.
  ///
  /// Mengembalikan null kalau peminjaman tidak ada atau bukan milik
  /// [kdDriver], supaya Driver tidak bisa membuka tugas orang lain.
  Future<DataResult<DriverTask?>> loadMyTask({
    required String kdPeminjaman,
    String? kdDriver,
  });
}

/// Service yang membaca penugasan dari `alur_driver.php?aksi=tugas`.
///
/// Endpoint itu dipakai karena data penugasan Driver perlu beberapa kolom
/// yang tidak dikirim endpoint lain, seperti persetujuan Driver, jenis tugas,
/// lokasi jemput, dan jarak tempuh.
class ApiDriverAssignmentService implements DriverTaskService {
  ApiDriverAssignmentService({ApiClient? client})
    : _client = client ?? ApiClient();

  static const String endpoint = 'alur_driver.php';

  final ApiClient _client;

  @override
  Future<DataResult<List<DriverTask>>> loadMyTasks({String? kdDriver}) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      return const DataResult.empty();
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        endpoint,
        query: {'aksi': 'tugas', 'kd_driver': kode},
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data penugasan tidak terbaca.');
      }

      final List<DriverTask> tugas = <DriverTask>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          tugas.add(DriverTask.dariJson(item));
        }
      }

      return tugas.isEmpty
          ? const DataResult.empty()
          : DataResult.success(tugas);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<DriverTask?>> loadMyTask({
    required String kdPeminjaman,
    String? kdDriver,
  }) async {
    final DataResult<List<DriverTask>> semua = await loadMyTasks(
      kdDriver: kdDriver,
    );

    if (semua.isError) {
      return DataResult<DriverTask?>.error(
        semua.errorMessage ?? 'Gagal memuat penugasan.',
      );
    }

    for (final DriverTask task in semua.data ?? const <DriverTask>[]) {
      if (task.kdPeminjaman == kdPeminjaman) {
        return DataResult<DriverTask?>.success(task);
      }
    }

    return const DataResult<DriverTask?>.empty();
  }
}

/// Pembacaan penugasan Driver dari `peminjaman.php`.
class ApiDriverTaskService implements DriverTaskService {
  ApiDriverTaskService({ApiClient? client}) : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static DriverTaskService Function()? testFactory;

  static DriverTaskService create() =>
      testFactory?.call() ?? ApiDriverTaskService();

  final ApiClient _client;

  @override
  Future<DataResult<List<DriverTask>>> loadMyTasks({String? kdDriver}) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      // Akun Driver belum ditautkan ke `dt_driver`. Bukan error: halaman
      // tetap boleh tampil dengan empty state.
      return const DataResult.empty();
    }

    try {
      final Map<String, dynamic> body = await _client.get('peminjaman.php');

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data penugasan tidak terbaca.');
      }

      final List<DriverTask> tugas = <DriverTask>[];
      for (final item in data) {
        if (item is! Map<String, dynamic>) {
          continue;
        }

        final DriverTask? task = parseTask(item);

        // Penjaga utama: hanya penugasan milik driver yang sedang login.
        if (task != null && task.milik(kode)) {
          tugas.add(task);
        }
      }

      // Yang terbaru di atas, supaya "Penugasan Terbaru" tidak perlu sorting
      // ulang di halaman.
      tugas.sort((a, b) => b.kdPeminjaman.compareTo(a.kdPeminjaman));

      return tugas.isEmpty
          ? const DataResult.empty()
          : DataResult.success(tugas);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<DriverTask?>> loadMyTask({
    required String kdPeminjaman,
    String? kdDriver,
  }) async {
    final DataResult<List<DriverTask>> semua = await loadMyTasks(
      kdDriver: kdDriver,
    );

    if (semua.isError) {
      return DataResult<DriverTask?>.error(
        semua.errorMessage ?? 'Gagal memuat penugasan.',
      );
    }

    for (final DriverTask task in semua.data ?? const <DriverTask>[]) {
      if (task.kdPeminjaman == kdPeminjaman) {
        return DataResult<DriverTask?>.success(task);
      }
    }

    // Tidak ditemukan berarti bukan milik driver ini.
    return const DataResult<DriverTask?>.empty();
  }

  /// Mengubah satu baris `peminjaman.php` menjadi [DriverTask].
  ///
  /// Baris tanpa `kd_driver` menghasilkan null: penugasan yang belum punya
  /// driver bukan milik siapa pun dan tidak boleh muncul di area Driver.
  static DriverTask? parseTask(Map<String, dynamic> json) {
    final String kdPeminjaman = _teks(json['kd_peminjaman']);
    if (kdPeminjaman.isEmpty) {
      return null;
    }

    final String kdDriver = _teks(json['kd_driver']);
    if (kdDriver.isEmpty) {
      return null;
    }

    final DriverTrip? perjalanan = _perjalanan(json['perjalanan']);

    return DriverTask(
      kdPeminjaman: kdPeminjaman,
      borrowerName: _teks(json['borrowerName'], '-'),
      borrowerPhone: _teks(json['borrowerPhone']),
      vehicleCode: _teks(json['vehicleCode'], '-'),
      vehicleName: _teks(json['vehicleName'], '-'),
      plateNumber: _teks(json['plateNumber'], '-'),
      vehicleType: _teks(json['vehicleType']) == 'motor'
          ? VehicleType.motor
          : VehicleType.mobil,
      kdDriver: kdDriver,
      driverName: _teks(json['driverName'], '-'),
      startDate: _teks(json['startDate'], '-'),
      startTime: _teks(json['startTime'], '-'),
      returnDate: _teks(json['returnDate'], '-'),
      returnTime: _teks(json['returnTime'], '-'),
      tujuan: _teks(json['tujuan'], '-'),
      keperluan: _teks(json['keperluan']),
      jumlahPenumpang: _angka(json['jumlah_penumpang']),
      status: _teks(json['status'], '-'),
      statusKode: LoanStatusKodeX.dariKode(_teks(json['status_kode'])),
      perjalanan: perjalanan,
      kapasitas: _angka(json['kapasitas']),
      jenisBbmKendaraan: _teks(json['jenisBbmKendaraan']),
      catatan: json['catatan'] == null ? null : _teks(json['catatan']),
      accDriver: _accDriver(json['acc_driver']),
    );
  }

  /// Membaca persetujuan Driver dari `dt_peminjaman.acc_driver`.
  ///
  /// Nilai yang tidak dikirim backend dianggap belum diterima, supaya Driver
  /// tetap harus menekan tombol terima sebelum perjalanan boleh dimulai.
  static bool _accDriver(Object? value) {
    final String kode = _teks(value).toUpperCase();
    return kode == 'D' || kode == '1' || kode == 'TRUE';
  }

  static DriverTrip? _perjalanan(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }

    final String kd = _teks(json['kd_perjalanan'] ?? json['id']);
    if (kd.isEmpty) {
      return null;
    }

    return DriverTrip(
      kdPerjalanan: kd,
      status: TripStatusX.dariKode(_teks(json['status'])),
      kmAwal: _desimal(json['kmAwal'] ?? json['km_awal']),
      kmAkhir: _desimal(json['kmAkhir'] ?? json['km_akhir']),
      tanggalBerangkat: _teks(
        json['tanggalBerangkat'] ?? json['tanggal_berangkat'],
      ),
      jamBerangkat: _teks(json['jamBerangkat'] ?? json['jam_berangkat']),
      tanggalKembali: _teks(json['tanggalKembali'] ?? json['tanggal_kembali']),
      jamKembali: _teks(json['jamKembali'] ?? json['jam_kembali']),
      keterangan: _teks(json['keterangan']),
    );
  }
}

String _teks(Object? value, [String fallback = '']) {
  final String text = '$value'.trim();
  if (text.isEmpty || text == 'null') {
    return fallback;
  }
  return text;
}

int? _angka(Object? value) {
  if (value == null) {
    return null;
  }
  return int.tryParse('$value'.trim());
}

double? _desimal(Object? value) {
  if (value == null) {
    return null;
  }
  return double.tryParse('$value'.trim());
}
