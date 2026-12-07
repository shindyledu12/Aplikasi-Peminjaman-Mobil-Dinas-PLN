import '../models/vehicle.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Hasil penyimpanan pengisian BBM beserta perjalanan yang ikut tersimpan.
class FuelResult {
  const FuelResult({
    required this.kdTransaksi,
    required this.jenisBbm,
    required this.hargaPerLiter,
    required this.total,
    required this.perjalananSelesai,
    this.kdPerjalanan,
    this.peminjamanDitutup,
    this.kendaraanStatus,
  });

  final String kdTransaksi;
  final String jenisBbm;
  final int hargaPerLiter;
  final int total;

  /// True kalau perjalanan ikut ditandai selesai dan kendaraan kembali tersedia.
  final bool perjalananSelesai;
  final String? kdPerjalanan;

  /// Nomor peminjaman yang ikut ditutup.
  ///
  /// Null berarti server tidak menemukan peminjaman aktif untuk kendaraan
  /// ini, jadi embora transaksi tersimpan, status peminjaman belum berubah.
  final String? peminjamanDitutup;

  /// Status kendaraan setelah disimpan, misalnya `Tersedia`.
  final String? kendaraanStatus;

  /// True kalau tidak ada peminjaman yang bisa ditutup.
  ///
  /// Halaman memakai ini untuk memberi tahu user, bukan diam-diam
  /// menyatakan berhasil padahal perjalanannya belum selesai.
  bool get tanpaPeminjaman => (peminjamanDitutup ?? '').isEmpty;
}

/// Hasil unggah bukti.
class UploadResult {
  const UploadResult({
    required this.namaFile,
    required this.namaAsli,
    required this.ukuran,
    required this.url,
  });

  final String namaFile;
  final String namaAsli;
  final int ukuran;

  /// URL lengkap gambar di server, siap dipakai `Image.network`.
  final String url;
}

/// Hasil penyimpanan pengisian Daya Listrik.
class ChargingResult {
  const ChargingResult({
    required this.kdCharging,
    required this.golongan,
    required this.tarifPerKwh,
    required this.total,
    required this.perjalananSelesai,
    this.kdPerjalanan,
    this.peminjamanDitutup,
    this.kendaraanStatus,
  });

  final String kdCharging;
  final String golongan;
  final double tarifPerKwh;
  final double total;

  /// True kalau perjalanan ikut ditandai selesai dan kendaraan kembali tersedia.
  final bool perjalananSelesai;
  final String? kdPerjalanan;

  /// Nomor peminjaman yang ikut ditutup; null berarti tidak ada yang ditutup.
  final String? peminjamanDitutup;

  /// Status kendaraan setelah disimpan, misalnya `Tersedia`.
  final String? kendaraanStatus;

  /// True kalau tidak ada peminjaman yang bisa ditutup.
  bool get tanpaPeminjaman => (peminjamanDitutup ?? '').isEmpty;
}

/// Kontrak sumber data isi BBM dan bukti.
abstract class FuelService {
  Future<DataResult<FuelResult>> saveFuel({
    required Vehicle vehicle,
    required String kdBbm,
    required int liter,
    required int hargaPerLiter,
    required int km,
    required DateTime tanggal,
    String keterangan,
    String foto,
    bool selesaiPerjalanan,
    String? kdPeminjaman,
    int? kmAwal,
  });

  Future<DataResult<UploadResult>> uploadProof({
    String filePath,
    List<int>? bytes,
    String kdUser,
    String kdPeminjaman,
    String jenis,
    String? filename,
  });

  /// Menyimpan pengisian Daya Listrik ke `dt_transaksi_charging`.
  Future<DataResult<ChargingResult>> saveCharging({
    required Vehicle vehicle,
    required String kdTarif,
    required double kwh,
    required int km,
    required DateTime tanggal,
    String keterangan,
    String foto,
    bool selesaiPerjalanan,
    String? kdPeminjaman,
    int? kmAwal,
  });
}

/// Service isi BBM, unggah bukti, dan penyelesaian perjalanan.
class ApiFuelService implements FuelService {
  ApiFuelService({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static FuelService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static FuelService create() => testFactory?.call() ?? ApiFuelService();

  /// Menyimpan pengisian BBM ke `dt_transaksi_bbm`.
  ///
  /// Kalau [selesaiPerjalanan] true, perjalanan pada `dt_perjalanan` ikut
  /// ditutup, peminjaman jadi Selesai, dan kendaraan kembali bisa dipesan.
  @override
  Future<DataResult<FuelResult>> saveFuel({
    required Vehicle vehicle,
    required String kdBbm,
    required int liter,
    required int hargaPerLiter,
    required int km,
    required DateTime tanggal,
    String keterangan = '',
    String foto = '',
    bool selesaiPerjalanan = false,
    String? kdPeminjaman,
    int? kmAwal,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.post(
        'transaksi_bbm.php',
        body: {
          'kd_kendaraan': vehicle.code,
          'kd_bbm': kdBbm,
          'harga_bbm': hargaPerLiter,
          'liter': liter,
          'km': km,
          'tanggal': _tanggal(tanggal),
          'keterangan': keterangan,
          'foto': foto,
          'selesai': selesaiPerjalanan,
          if (kdPeminjaman != null && kdPeminjaman.isNotEmpty)
            'kd_peminjaman': kdPeminjaman,
          if (kmAwal != null && kmAwal > 0) 'km_awal': kmAwal,
        },
      );

      final perjalanan = body['perjalanan'];

      return DataResult.success(
        FuelResult(
          kdTransaksi: '${body['kd_transaksi_bbm'] ?? '-'}',
          jenisBbm: '${body['jenis_bbm'] ?? '-'}',
          hargaPerLiter: int.tryParse('${body['harga_per_liter'] ?? 0}') ?? 0,
          total: int.tryParse('${body['total'] ?? 0}') ?? 0,
          perjalananSelesai: perjalanan is Map<String, dynamic>
              ? perjalanan['selesai'] == true
              : false,
          kdPerjalanan: perjalanan is Map<String, dynamic>
              ? '${perjalanan['kd_perjalanan'] ?? ''}'
              : null,
          peminjamanDitutup: _teks(body['peminjaman']),
          kendaraanStatus: _teks(body['kendaraan_status']),
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengunggah foto bukti ke server dan mencatatnya di `dt_upload`.
  ///
  /// [filename] dikirim ke server sebagai nama berkas asli; dipakai halaman
  /// input supaya ekstensinya selalu jpg/png/webp sesuai yang diterima
  /// `upload.php`, apa pun nama file sementara dari galeri/kamera.
  ///
  /// [bytes] diisi oleh halaman input (hasil `XFile.readAsBytes`) supaya
  /// unggahan tetap jalan di web, tempat `dart:io` tidak tersedia.
  @override
  Future<DataResult<UploadResult>> uploadProof({
    String filePath = '',
    List<int>? bytes,
    String kdUser = '',
    String kdPeminjaman = '',
    String jenis = 'bukti_bbm',
    String? filename,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.uploadFile(
        endpoint: 'upload.php',
        fileField: 'file',
        filePath: filePath,
        bytes: bytes,
        filename: filename,
        fields: {
          'kd_user': kdUser,
          'kd_peminjaman': kdPeminjaman,
          'jenis': jenis,
        },
      );

      return DataResult.success(
        UploadResult(
          namaFile: '${body['nama_file'] ?? ''}',
          namaAsli: '${body['nama_file_asli'] ?? body['nama_asli'] ?? ''}',
          ukuran: int.tryParse('${body['ukuran'] ?? 0}') ?? 0,
          url: '${body['url'] ?? ''}',
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  static String _tanggal(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  /// Menyimpan pengisian Daya Listrik ke `dt_transaksi_charging`.
  ///
  /// Kalau [selesaiPerjalanan] true, perjalanan pada `dt_perjalanan` ikut
  /// ditutup, peminjaman jadi Selesai, dan kendaraan kembali bisa dipesan.
  /// [foto] berisi nama file bukti hasil unggahan; kosong bila tanpa foto.
  @override
  Future<DataResult<ChargingResult>> saveCharging({
    required Vehicle vehicle,
    required String kdTarif,
    required double kwh,
    required int km,
    required DateTime tanggal,
    String keterangan = '',
    String foto = '',
    bool selesaiPerjalanan = false,
    String? kdPeminjaman,
    int? kmAwal,
  }) async {
    try {
      final Map<String, dynamic> body = await _client.post(
        'transaksi_listrik.php',
        body: {
          'kd_kendaraan': vehicle.code,
          'kd_tarif': kdTarif,
          'kwh': kwh,
          'km_akhir': km,
          'tanggal': _tanggal(tanggal),
          'foto': foto,
          'keterangan': keterangan,
          'selesai': selesaiPerjalanan,
          if (kdPeminjaman != null && kdPeminjaman.isNotEmpty)
            'kd_peminjaman': kdPeminjaman,
          if (kmAwal != null && kmAwal > 0) 'km_awal': kmAwal,
        },
      );

      final perjalanan = body['perjalanan'];

      return DataResult.success(
        ChargingResult(
          kdCharging: '${body['kd_charging'] ?? '-'}',
          golongan: '${body['golongan'] ?? '-'}',
          tarifPerKwh: _desimal(body['tarif_per_kwh']),
          total: _desimal(body['total']),
          perjalananSelesai: perjalanan is Map<String, dynamic>
              ? perjalanan['selesai'] == true
              : false,
          kdPerjalanan: perjalanan is Map<String, dynamic>
              ? '${perjalanan['kd_perjalanan'] ?? ''}'
              : null,
          peminjamanDitutup: _teks(body['peminjaman']),
          kendaraanStatus: _teks(body['kendaraan_status']),
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengubah nilai dari server menjadi teks; string kosong menjadi `null`.
  ///
  /// Dipakai untuk membaca nomor peminjaman dan status kendaraan, yang boleh
  /// kosong kalau server tidak mengirimnya.
  static String? _teks(Object? value) {
    if (value == null) {
      return null;
    }

    final text = '$value'.trim();

    return text.isEmpty || text == 'null' ? null : text;
  }

  /// Server bisa mengirim angka sebagai number maupun teks, jadi dibaca
  /// dengan [double.tryParse] yang sudah tolerant.
  static double _desimal(Object? value) {
    if (value == null) {
      return 0;
    }

    return double.tryParse('$value'.trim()) ?? 0;
  }
}
