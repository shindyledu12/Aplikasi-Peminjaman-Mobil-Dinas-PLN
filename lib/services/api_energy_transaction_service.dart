import '../models/history_models.dart';
import 'api_client.dart';
import 'api_history_service.dart';

export 'data_result.dart';

/// Kontrak sumber data untuk satu transaksi pengisian energi.
///
/// Terpisah dari [HistoryService] karena fungsinya berbeda: riwayat
/// mengembalikan daftar, sedangkan kontrak ini mengembalikan satu transaksi
/// tertentu yang dicari lewat kodenya sendiri.
abstract class EnergyTransactionService {
  /// Mengambil satu transaksi pengisian.
  ///
  /// [idTransaksi] adalah kode unik baris itu dari database
  /// (`TRX...` untuk BBM, `CHG...` untuk daya listrik). Implementasi wajib
  /// mencocokkan kode itu, bukan mengambil baris pertama atau baris pada
  /// indeks tertentu.
  Future<DataResult<EnergyHistory>> loadDetail({
    required String idTransaksi,
    required HistoryEnergyType type,

    /// Kode kendaraan pemilik transaksi, dipakai untuk mempersempit
    /// permintaan. Nilai kosong berarti tanpa filter.
    String? kdKendaraan,
  });
}

/// Implementasi [EnergyTransactionService] yang membaca `riwayat.php`.
///
/// Backend belum menyediakan endpoint satu-transaksi, jadi daftar pengisian
/// diambil lebih dulu lalu baris yang benar dipilih berdasarkan kode
/// transaksinya. Sifatnya:
/// - Data yang tampil tetap dari database, bukan dummy.
/// - Baris lain (termasuk pengisian pada tanggal lain) tidak ikut terbawa,
///   karena hanya kode yang cocok yang dipakai.
/// - Pencocokan dilakukan pada kode transaksi, jadi urutan daftar tidak
///   berpengaruh dan dua pengisian pada tanggal yang sama tetap terpisah.
class ApiEnergyTransactionService implements EnergyTransactionService {
  ApiEnergyTransactionService({ApiClient? client})
    : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini
  /// supaya halaman tidak memanggil HTTP sungguhan.
  static EnergyTransactionService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static EnergyTransactionService create() =>
      testFactory?.call() ?? ApiEnergyTransactionService();

  final ApiClient _client;

  @override
  Future<DataResult<EnergyHistory>> loadDetail({
    required String idTransaksi,
    required HistoryEnergyType type,
    String? kdKendaraan,
  }) async {
    final kode = idTransaksi.trim();
    if (kode.isEmpty) {
      // Tanpa kode transaksi tidak ada cara memastikan baris mana yang
      // dimaksud, jadi lebih baik memberi tahu daripada menampilkan
      // transaksi yang salah.
      return const DataResult.error(
        'Aktivitas ini tidak punya kode transaksi, jadi detailnya tidak bisa '
        'ditampilkan.',
      );
    }

    // Disalin ke variabel lokal supaya penyaringan di bawah memakai satu
    // bentuk data yang sudah dipastikan tidak null.
    final String? kendaraan = kdKendaraan;

    try {
      final Map<String, dynamic> body = await _client.get(
        'riwayat.php',
        query: {
          'jenis': type == HistoryEnergyType.bbm ? 'bbm' : 'listrik',
          if (kendaraan != null && kendaraan.isNotEmpty)
            'kd_kendaraan': kendaraan,
        },
      );

      final rawData = body['data'];
      List<dynamic> data;
      if (rawData is List) {
        data = rawData;
      } else if (rawData is Map<String, dynamic>) {
        final key = type == HistoryEnergyType.bbm
            ? 'transaksi_bbm'
            : 'transaksi_listrik';
        data = (rawData[key] as List<dynamic>?) ?? [];
      } else {
        return const DataResult.error('Data pengisian tidak terbaca.');
      }

      EnergyHistory? ditemukan;
      for (final baris in data) {
        if (baris is! Map<String, dynamic>) {
          continue;
        }
        final idStr = '${baris['id'] ?? baris['kd_charging'] ?? baris['kd_transaksi_bbm'] ?? ''}'.trim();
        final pjmStr = '${baris['kd_peminjaman'] ?? ''}'.trim();
        if (idStr != kode && pjmStr != kode) {
          continue;
        }
        // Berhenti di kode pertama yang cocok: satu kode berarti satu
        // transaksi, jadi tidak perlu menggabungkan baris lain.
        ditemukan = ApiHistoryService.parseEnergy(baris, type);
        break;
      }

      if (ditemukan == null) {
        return const DataResult.error(
          'Data pengisian ini sudah tidak tersedia di server.',
        );
      }

      return DataResult.success(ditemukan);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
}
