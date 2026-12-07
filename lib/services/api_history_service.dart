import '../models/history_models.dart';
import 'api_client.dart';
import 'history_service.dart';

export 'history_service.dart';

/// Implementasi [HistoryService] yang membaca riwayat dari backend PHP.
class ApiHistoryService implements HistoryService {
  ApiHistoryService({ApiClient? client, this.kdKendaraan, this.kdUser})
    : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory
  /// ini supaya halaman tidak memanggil HTTP sungguhan.
  static HistoryService Function(String? kdKendaraan)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static HistoryService create([String? kdKendaraan, String? kdUser]) =>
      testFactory?.call(kdKendaraan) ??
      ApiHistoryService(kdKendaraan: kdKendaraan, kdUser: kdUser);

  final ApiClient _client;

  /// Kode kendaraan yang difilter, mis. `KDN-001`.
  final String? kdKendaraan;

  /// Kode user yang difilter, mis. `USR002`.
  final String? kdUser;

  @override
  Future<DataResult<List<TripHistory>>> loadTrips() =>
      _load<TripHistory>(jenis: 'perjalanan', parse: _parseTrip);

  @override
  Future<DataResult<List<EnergyHistory>>> loadEnergy({
    required HistoryEnergyType type,
  }) => _load<EnergyHistory>(
    jenis: type == HistoryEnergyType.bbm ? 'bbm' : 'listrik',
    parse: (json) => parseEnergy(json, type),
  );

  /// Menerjemahkan satu baris `riwayat.php` menjadi [EnergyHistory].
  ///
  /// Dipakai oleh daftar riwayat (di bawah) dan oleh detail satu aktivitas,
  /// sehingga baris yang tampil di detail identik dengan baris yang sama di
  /// daftar — tidak ada dua bentuk penulisan untuk satu transaksi.
  ///
  /// [type] diambil dari tab yang aktif, bukan dari isi JSON, supaya label
  /// BBM/Listrik di kartu selalu sesuai tabnya.
  static EnergyHistory parseEnergy(
    Map<String, dynamic> json,
    HistoryEnergyType type,
  ) => EnergyHistory(
    // Kode transaksi dipakai sebagai penanda unik saat membuka detail satu
    // aktivitas, jadi harus ikut terbaca sejak daftar riwayat.
    id: _teks(json['id'], ''),
    type: type,
    name: _teks(json['name'], '-'),
    date: _teks(json['date'], '-'),
    amount: _teks(json['amount'], '-'),
    unit: _teks(json['unit'], '-'),
    pricePerUnit: _teks(json['pricePerUnit'], '-'),
    totalCost: _teks(json['totalCost'], '-'),
    distanceKm: _teks(json['distanceKm'], '-'),
    // Kendaraan pemilik pengisian dari `dt_kendaraan`; backend memakai
    // kode kendaraan sebagai nama kalau kendaraannya sudah dihapus.
    vehicle: _teks(json['vehicleName'], '-'),
    plate: _teks(json['plateNumber'], '-'),
    location: _teks(json['location'], '-'),
    // Backend mengirim URL lengkap, atau string kosong kalau
    // pengisiannya disimpan tanpa foto.
    foto: _teks(json['foto'], ''),
  );

  Future<DataResult<List<T>>> _load<T>({
    required String jenis,
    required T? Function(Map<String, dynamic>) parse,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'riwayat.php',
        query: {
          'jenis': jenis,
          if (kdKendaraan != null && kdKendaraan!.isNotEmpty)
            'kd_kendaraan': kdKendaraan!,
          if (kdUser != null && kdUser!.isNotEmpty)
            'kd_user': kdUser!,
        },
      );

      final rawData = body['data'];
      List<dynamic> data;
      if (rawData is List) {
        data = rawData;
      } else if (rawData is Map<String, dynamic>) {
        final key = jenis == 'bbm'
            ? 'transaksi_bbm'
            : (jenis == 'listrik' || jenis == 'charging'
                ? 'transaksi_listrik'
                : 'pengajuan');
        data = (rawData[key] as List<dynamic>?) ?? [];
      } else {
        return DataResult<List<T>>.error('Data riwayat tidak terbaca.');
      }

      final items = <T>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          final parsed = parse(item);
          if (parsed != null) {
            items.add(parsed);
          }
        }
      }

      if (items.isEmpty) {
        return DataResult<List<T>>.empty();
      }
      return DataResult<List<T>>.success(items);
    } on ApiException catch (e) {
      return DataResult<List<T>>.error(e.message);
    }
  }

  static TripHistory? _parseTrip(Map<String, dynamic> json) => TripHistory(
    date: _teks(json['date'], '-'),
    origin: _teks(json['origin'], '-'),
    destination: _teks(json['destination'], '-'),
    distanceKm: _teks(json['distanceKm'], '-'),
    duration: _teks(json['duration'], '-'),
  );

  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    return text.isEmpty || text == 'null' ? fallback : text;
  }
}
