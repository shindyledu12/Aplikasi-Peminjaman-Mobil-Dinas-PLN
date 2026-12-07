import '../models/pelacakan_perjalanan.dart';
import '../models/titik_lokasi.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Kontrak untuk membaca dan mengirim posisi kendaraan.
///
/// Dipakai halaman peta User (pembaca) dan halaman perjalanan Driver
/// (pengirim). Keduanya memanggil backend yang sama, jadi status dan
/// posisi yang terlihat di dua perangkat dijamin berasal dari satu
/// sumber kebenaran di database.
abstract class TripTrackingService {
  /// Memuat ringkasan pelacakan satu peminjaman.
  ///
  /// [kdUser] untuk pemilik peminjaman ATAU [kdDriver] untuk driver yang
  /// ditugaskan — salah satunya wajib ada, sesuai validasi backend.
  Future<DataResult<PelacakanPerjalanan>> muatPelacakan({
    required String kdPeminjaman,
    String? kdUser,
    String? kdDriver,
  });

  /// Mengirim posisi kendaraan terkini selama perjalanan berjalan.
  ///
  /// Melempar [ApiException] berisi pesan backend ketika ditolak
  /// (bukan driver bertugas, perjalanan tidak berjalan, dst).
  Future<void> kirimLokasi({
    required String kdPeminjaman,
    required String kdDriver,
    required TitikLokasi titik,
  });
}

/// Service [TripTrackingService] berbasis `pelacakan.php` + `alur_driver.php`.
class ApiTripTrackingService implements TripTrackingService {
  ApiTripTrackingService({ApiClient? client})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static TripTrackingService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static TripTrackingService create() =>
      testFactory?.call() ?? ApiTripTrackingService();

  @override
  Future<DataResult<PelacakanPerjalanan>> muatPelacakan({
    required String kdPeminjaman,
    String? kdUser,
    String? kdDriver,
  }) async {
    try {
      final Map<String, dynamic> query = <String, dynamic>{
        'kd_peminjaman': kdPeminjaman,
      };
      if (kdUser != null && kdUser.isNotEmpty) {
        query['kd_user'] = kdUser;
      }
      if (kdDriver != null && kdDriver.isNotEmpty) {
        query['kd_driver'] = kdDriver;
      }

      final Map<String, dynamic> body = await _client.get(
        'pelacakan.php',
        query: query,
      );

      final data = body['data'];
      final PelacakanPerjalanan? pelacakan =
          PelacakanPerjalanan.dariJson(
            data is Map<String, dynamic> ? data : null,
          );

      if (pelacakan == null) {
        return const DataResult<PelacakanPerjalanan>.error(
          'Data pelacakan tidak terbaca.',
        );
      }

      return DataResult<PelacakanPerjalanan>.success(pelacakan);
    } on ApiException catch (e) {
      return DataResult<PelacakanPerjalanan>.error(e.message);
    }
  }

  @override
  Future<void> kirimLokasi({
    required String kdPeminjaman,
    required String kdDriver,
    required TitikLokasi titik,
  }) async {
    await _client.post('alur_driver.php', body: {
      'aksi': 'lokasi',
      'kd_peminjaman': kdPeminjaman,
      'kd_driver': kdDriver,
      'lat': titik.lat,
      'lng': titik.lng,
    });
  }
}
