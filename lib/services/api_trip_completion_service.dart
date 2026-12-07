import 'api_client.dart';
import 'data_result.dart';

/// Kontrak penyelesaian perjalanan tanpa data energi (dipakai form BBM
/// dan form daya listrik yang dikosongkan).
abstract class TripCompletionService {
  Future<DataResult<String>> selesaikanPerjalanan({
    required String kdKendaraan,
    String? kdPeminjaman,
    int? kmAkhir,
    int? kmAwal,
    String? keterangan,
  });
}

/// Menyelesaikan perjalanan lewat `transaksi_bbm.php` dengan flag `selesai`.
///
/// Endpoint yang sama dipakai untuk menyimpan pengisian BBM, tapi request
/// ini TIDAK mengirim `liter` sama sekali: form BBM bersifat opsional, jadi
/// perjalanan tetap tertutup tanpa angka BBM yang dikarang. Server hanya
/// menutup `dt_perjalanan`, `dt_peminjaman`, dan mengembalikan kendaraan.
class ApiTripCompletionService implements TripCompletionService {
  ApiTripCompletionService({ApiClient? client})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static TripCompletionService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static TripCompletionService create() =>
      testFactory?.call() ?? ApiTripCompletionService();

  @override
  Future<DataResult<String>> selesaikanPerjalanan({
    required String kdKendaraan,
    String? kdPeminjaman,
    int? kmAkhir,
    int? kmAwal,
    String? keterangan,
  }) async {
    if (kdKendaraan.isEmpty) {
      return const DataResult.error('Kode kendaraan tidak boleh kosong.');
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        'transaksi_bbm.php',
        body: {
          'kd_kendaraan': kdKendaraan,
          'km': kmAkhir ?? 0,
          'selesai': true,
          // Tanpa `liter`/`kd_bbm`/`harga`: backend menerima request ini
          // sebagai penutup perjalanan, bukan transaksi pengisian.
          'keterangan': (keterangan ?? '').isEmpty
              ? 'Perjalanan selesai'
              : keterangan,
          if (kdPeminjaman != null && kdPeminjaman.isNotEmpty)
            'kd_peminjaman': kdPeminjaman,
          if (kmAwal != null && kmAwal > 0) 'km_awal': kmAwal,
        },
      );

      final message = body['message'];
      return DataResult.success(
        message is String && message.isNotEmpty
            ? message
            : 'Perjalanan selesai.',
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
}
