import 'dart:typed_data';

import '../models/fueling_request.dart';
import '../models/titik_lokasi.dart';
import '../utils/api_config.dart';
import 'api_client.dart';
import 'data_result.dart';

export 'data_result.dart';

/// Kontrak pengajuan pengisian dan lifecycle perjalanan Driver.
///
/// Pemisahan ini disengaja: mengirim pengajuan, disetujui Admin, dan
/// diwujudkan menjadi transaksi pengisian adalah tiga hal berbeda, dan tidak
/// boleh dianggap selesai hanya karena Driver mengirim formulir.
abstract class FillingRequestService {
  /// Semua pengajuan milik [kdDriver].
  Future<DataResult<List<FillingRequest>>> loadMyRequests({String? kdDriver});

  /// Driver menerima penugasannya.
  ///
  /// Persetujuan Admin belum cukup untuk memulai perjalanan: Driver juga
  /// harus menerimanya.
  Future<DataResult<String?>> acceptTask({
    required String kdPeminjaman,
    required String kdDriver,
    required String kdUser,
  });

  /// Mengirim pengajuan pengisian baru.
  ///
  /// [fotoIndikator] dan [fotoOdometer] adalah nama berkas yang sudah
  /// diunggah ke server lewat `upload.php`.
  Future<DataResult<FillingRequest>> submitRequest({
    required FillingRequest request,
    required String kdUser,
  });

  /// Mengirim pengajuan pengisian energi (BBM / listrik) mandiri oleh Driver tanpa penugasan Admin.
  Future<DataResult<FillingRequest>> submitSelfServiceFueling({
    required String kdDriver,
    required String kdKendaraan,
    required String kdBbm,
    required double liter,
    required String kdUser,
    double? km,
    double? indikator,
    String? catatan,
    String? foto,
    int? hargaPerLiter,
    EnergyKind energi = EnergyKind.bbm,
    String? kdTarif,
    double? kwh,
  });

  /// Mengunggah satu foto dan mengembalikan nama berkasnya di server.
  Future<DataResult<String>> uploadFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  });

  /// Admin menyetujui pengajuan pengisian.
  Future<DataResult<String?>> approveRequest({required String kdPengisian});

  /// Admin menolak pengajuan pengisian, dengan alasan.
  Future<DataResult<String?>> rejectRequest({
    required String kdPengisian,
    required String catatan,
  });

  /// Mengunggah satu foto ke server dan mengembalikan nama berkasnya.
  ///
  /// Dipakai sebelum mengirim pengajuan, supaya foto benar-benar tersimpan
  /// di server dan bisa dilihat Admin dari perangkat lain.
  Future<DataResult<String>> unggahFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  });

  /// Semua pengajuan, dipakai area Admin.
  Future<DataResult<List<FillingRequest>>> loadAllRequests();

  /// Menyimpan data keberangkatan sebuah peminjaman.
  ///
  /// Berisi perkiraan jarak tempuh yang dihitung User dari titik jemput ke
  /// tujuan, dan jam rencana mulai serta selesai. Ketiganya dipakai Driver
  /// di form penugasan sebagai panduan perjalanan.
  ///
  /// Jam boleh dikosongkan kalau peminjaman dibuat tanpa jam rencana.
  ///
  /// [lokasiJemput], [jemput], dan [tujuanTitik] adalah titik peta yang
  /// dipilih User di form; semuanya opsional dan hanya dipakai peta
  /// pelacakan. Pasangan koordinat yang tidak lengkap diabaikan server.
  Future<DataResult<String?>> simpanKeberangkatan({
    required String kdPeminjaman,
    required double jarakKm,
    String? jamMulai,
    String? jamSelesai,
    String? lokasiJemput,
    TitikLokasi? jemput,
    TitikLokasi? tujuanTitik,
  });

  /// Membaca perkiraan jarak tempuh sebuah peminjaman.
  ///
  /// Null kalau jaraknya belum pernah disimpan.
  Future<DataResult<double?>> ambilJarak({required String kdPeminjaman});

  /// Menandai perjalanan berjalan.
  ///
  /// Peminjaman berdriver memakai [kdDriver]; peminjaman tanpa driver
  /// (motor) mengirim [kdUser] saja karena tidak ada driver bertugas.
  Future<DataResult<String?>> startTrip({
    required String kdPeminjaman,
    required String kdDriver,
    String? kdUser,
  });

  /// Menyimpan bukti struk setelah pengajuan pengisian disetujui.
  Future<DataResult<String?>> saveReceipt({
    String kdPeminjaman = '',
    String? kdPengisian,
    required String kdDriver,
    required String fotoStruk,
  });

  /// Menutup perjalanan beserta odometer dan bukti pengisian.
  ///
  /// Sama seperti [startTrip]: driver memakai [kdDriver], motor memakai
  /// [kdUser].
  Future<DataResult<String?>> completeTrip({
    required String kdPeminjaman,
    required String kdDriver,
    required double kmAwal,
    required double kmAkhir,
    required String tanggal,
    required String jam,
    String keterangan = '',
    String? fotoStruk,
    String? kdUser,
  });
}

/// Implementasi yang memanggil endpoint `alur_driver.php`.
///
/// Endpoint ini belum ada di server yang sedang berjalan. Salin berkas
/// `server/php/alur_driver.php` dari project ini ke folder
/// `flutterpln_api/api/` di server, lalu muat ulang aplikasi.
class ApiFuelingRequestService implements FillingRequestService {
  ApiFuelingRequestService({ApiClient? client})
    : _client = client ?? ApiClient();

  static FillingRequestService Function()? testFactory;

  static FillingRequestService create() =>
      testFactory?.call() ?? ApiFuelingRequestService();

  /// Nama endpoint yang handles semua aksi alur Driver.
  static const String endpoint = 'alur_driver.php';

  final ApiClient _client;

  @override
  Future<DataResult<List<FillingRequest>>> loadMyRequests({
    String? kdDriver,
  }) async {
    final String kode = (kdDriver ?? '').trim();
    if (kode.isEmpty) {
      return const DataResult.empty();
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        endpoint,
        query: {'aksi': 'daftar', 'kd_driver': kode},
      );

      return _daftar(body);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<List<FillingRequest>>> loadAllRequests() async {
    try {
      final Map<String, dynamic> body = await _client.get(
        endpoint,
        query: {'aksi': 'daftar'},
      );

      return _daftar(body);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  DataResult<List<FillingRequest>> _daftar(Map<String, dynamic> body) {
    final data = body['data'];
    if (data is! List) {
      return const DataResult.error('Data pengajuan pengisian tidak terbaca.');
    }

    final List<FillingRequest> items = <FillingRequest>[];
    for (final item in data) {
      if (item is Map<String, dynamic>) {
        items.add(parseRequest(item));
      }
    }

    items.sort(
      (FillingRequest a, FillingRequest b) =>
          b.kdPengisian.compareTo(a.kdPengisian),
    );

    return items.isEmpty ? const DataResult.empty() : DataResult.success(items);
  }

  @override
  Future<DataResult<String?>> acceptTask({
    required String kdPeminjaman,
    required String kdDriver,
    required String kdUser,
  }) async {
    if (kdPeminjaman.isEmpty) {
      return const DataResult.error('Nomor peminjaman tidak tersedia.');
    }

    try {
      await _client.post(
        endpoint,
        body: {
          'aksi': 'terima',
          'kd_peminjaman': kdPeminjaman,
          'kd_driver': kdDriver,
          'kd_user': kdUser,
        },
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<FillingRequest>> submitRequest({
    required FillingRequest request,
    required String kdUser,
  }) async {
    if (request.kdPeminjaman.isEmpty) {
      return const DataResult.error('Nomor peminjaman tidak tersedia.');
    }
    if (!request.punyaFotoIndikator) {
      // Foto indikator wajib, karena di pakai Admin saat menilai pengajuan.
      return const DataResult.error(
        'Foto indikator wajib diisi sebelum pengajuan dikirim.',
      );
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        endpoint,
        body: {
          'aksi': 'pengajuan',
          'kd_peminjaman': request.kdPeminjaman,
          'kd_driver': request.kdDriver,
          'kd_user': kdUser,
          'energi': request.energi.name,
          'jenis_bbm': request.jenisBbm,
          // Kode master `dt_bbm` dipakai server supaya harga dan jenisnya
          // benar-benar sama dengan yang tercatat di database. Kode pilihan
          // Driver dipakai kalau ada; kalau tidak, turunkan dari nama jenis
          // BBM.
          'kd_bbm': request.kdBbm.isNotEmpty
              ? request.kdBbm
              : JenisBbm.dariKendaraan(request.jenisBbm).kode,
          // Tarif listrik yang dipilih Driver. Kalau kosong, server memakai
          // tarif aktif yang paling baru.
          'kd_tarif': request.kdTarif,
          'indikator': request.indikator,
          if (request.liter != null) 'liter': request.liter,
          if (request.kwh != null) 'kwh': request.kwh,
          'catatan': request.catatan,
          'foto': request.fotoIndikator ?? '',
          if (request.fotoOdometer != null && request.fotoOdometer!.isNotEmpty)
            'foto_odometer': request.fotoOdometer,
        },
      );

      final data = body['data'];
      return DataResult.success(
        data is Map<String, dynamic>
            ? parseRequest(data)
            : request.copyWith(
                status: FillingRequestStatus.menunggu,
                tanggal: _teks(body['tanggal']),
              ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
  @override
  Future<DataResult<FillingRequest>> submitSelfServiceFueling({
    required String kdDriver,
    required String kdKendaraan,
    required String kdBbm,
    required double liter,
    required String kdUser,
    double? km,
    double? indikator,
    String? catatan,
    String? foto,
    int? hargaPerLiter,
    EnergyKind energi = EnergyKind.bbm,
    String? kdTarif,
    double? kwh,
  }) async {
    if (kdDriver.trim().isEmpty) {
      return const DataResult.error('Kode driver tidak tersedia.');
    }
    if (kdKendaraan.trim().isEmpty) {
      return const DataResult.error('Pilih kendaraan terlebih dahulu.');
    }
    final double jumlahUtama = energi == EnergyKind.listrik ? (kwh ?? liter) : liter;
    if (jumlahUtama <= 0) {
      return DataResult.error(
        energi == EnergyKind.listrik
            ? 'Jumlah daya listrik (kWh) harus lebih dari 0.'
            : 'Jumlah liter harus lebih dari 0.',
      );
    }
    if (foto == null || foto.trim().isEmpty) {
      return const DataResult.error('Foto bukti pengisian wajib dilampirkan.');
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        endpoint,
        body: {
          'aksi': 'pengajuan_mandiri',
          'kd_driver': kdDriver.trim(),
          'kd_kendaraan': kdKendaraan.trim(),
          'kd_user': kdUser.trim(),
          'energi': energi == EnergyKind.listrik ? 'listrik' : 'bbm',
          if (energi == EnergyKind.listrik) ...{
            'kd_tarif': (kdTarif != null && kdTarif.isNotEmpty) ? kdTarif : 'TARIF001',
            'kwh': jumlahUtama,
            'liter': jumlahUtama,
            if (hargaPerLiter != null && hargaPerLiter > 0) 'tarif_per_kwh': hargaPerLiter,
          } else ...{
            'kd_bbm': kdBbm.isNotEmpty ? kdBbm : 'BBM001',
            'liter': liter,
            if (hargaPerLiter != null && hargaPerLiter > 0) 'harga_bbm': hargaPerLiter,
          },
          if (km != null && km > 0) 'km': km,
          'indikator': indikator,
          if (catatan != null && catatan.trim().isNotEmpty) 'catatan': catatan.trim(),
          'foto': foto.trim(),
        },
      );

      final data = body['data'];
      if (data is Map<String, dynamic>) {
        return DataResult.success(parseRequest(data));
      }

      return DataResult.success(
        FillingRequest(
          kdPengisian: _teks(body['kd_pengisian']),
          kdPeminjaman: '',
          kdKendaraan: kdKendaraan,
          kdDriver: kdDriver,
          energi: energi,
          status: FillingRequestStatus.menunggu,
          kdBbm: energi == EnergyKind.listrik ? '' : kdBbm,
          kdTarif: energi == EnergyKind.listrik ? (kdTarif ?? '') : '',
          liter: energi == EnergyKind.listrik ? null : liter,
          kwh: energi == EnergyKind.listrik ? jumlahUtama : null,
          km: km,
          indikator: indikator,
          catatan: catatan ?? '',
          fotoIndikator: foto,
          tanggal: _teks(body['tanggal']),
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    } catch (e) {
      return DataResult.error('Gagal mengirim pengisian mandiri: $e');
    }
  }

  @override
  Future<DataResult<String>> uploadFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) async {
    if (bytes.isEmpty) {
      return const DataResult.error(
        'Berkas unggahan kosong. Pilih ulang foto.',
      );
    }

    try {
      final Map<String, dynamic> hasil = await _client.uploadFile(
        endpoint: 'upload.php',
        fileField: 'file',
        bytes: bytes,
        filename: filename,
        fields: <String, String>{
          'kd_user': kdUser,
          'kd_peminjaman': kdPeminjaman,
          'jenis': jenis,
        },
      );

      final dynamic data = hasil['data'];
      String namaFile = _teks(hasil['nama_file']);
      if (namaFile.isEmpty && data is Map<String, dynamic>) {
        namaFile = _teks(data['nama_file']);
      } else if (namaFile.isEmpty &&
          data is List &&
          data.isNotEmpty &&
          data.first is Map) {
        namaFile = _teks(data.first['nama_file']);
      }
      if (namaFile.isEmpty) {
        return const DataResult.error('Foto gagal diunggah. Coba lagi.');
      }

      return DataResult.success(namaFile);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String?>> simpanKeberangkatan({
    required String kdPeminjaman,
    required double jarakKm,
    String? jamMulai,
    String? jamSelesai,
    String? lokasiJemput,
    TitikLokasi? jemput,
    TitikLokasi? tujuanTitik,
  }) async {
    if (kdPeminjaman.isEmpty) {
      return const DataResult.error('Nomor peminjaman tidak tersedia.');
    }

    try {
      await _client.post(
        endpoint,
        body: <String, dynamic>{
          'aksi': 'simpan_keberangkatan',
          'kd_peminjaman': kdPeminjaman,
          'jarak_km': jarakKm,
          if (jamMulai != null && jamMulai.isNotEmpty) 'jam_mulai': jamMulai,
          if (jamSelesai != null && jamSelesai.isNotEmpty)
            'jam_selesai': jamSelesai,
          // Titik peta untuk pelacakan; opsional, server memvalidasi
          // rentang dan kelengkapan pasangan koordinatnya.
          if (lokasiJemput != null && lokasiJemput.isNotEmpty)
            'lokasi_jemput': lokasiJemput,
          if (jemput != null)
            'lat_jemput': jemput.lat, if (jemput != null)
            'lng_jemput': jemput.lng,
          if (tujuanTitik != null)
            'lat_tujuan': tujuanTitik.lat, if (tujuanTitik != null)
            'lng_tujuan': tujuanTitik.lng,
        },
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<double?>> ambilJarak({required String kdPeminjaman}) async {
    if (kdPeminjaman.isEmpty) {
      return const DataResult.success(null);
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        endpoint,
        query: {'aksi': 'ambil_jarak', 'kd_peminjaman': kdPeminjaman},
      );

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        return const DataResult.success(null);
      }

      return DataResult.success(_angka(data['jarak_km']));
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String>> unggahFoto({
    required List<int> bytes,
    required String filename,
    required String kdUser,
    required String kdPeminjaman,
    required String jenis,
  }) => uploadFoto(
    bytes: bytes,
    filename: filename,
    kdUser: kdUser,
    kdPeminjaman: kdPeminjaman,
    jenis: jenis,
  );

  @override
  Future<DataResult<String?>> approveRequest({
    required String kdPengisian,
  }) async {
    if (kdPengisian.isEmpty) {
      return const DataResult.error('Kode pengajuan tidak tersedia.');
    }

    try {
      await _client.post(
        endpoint,
        body: {'aksi': 'setujui', 'kd_pengisian': kdPengisian},
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String?>> rejectRequest({
    required String kdPengisian,
    required String catatan,
  }) async {
    if (kdPengisian.isEmpty) {
      return const DataResult.error('Kode pengajuan tidak tersedia.');
    }
    if (catatan.trim().isEmpty) {
      // Alasan wajib, supaya Driver tahu apa yang harus diperbaiki.
      return const DataResult.error('Alasan penolakan wajib diisi.');
    }

    try {
      await _client.post(
        endpoint,
        body: {
          'aksi': 'tolak',
          'kd_pengisian': kdPengisian,
          'catatan_admin': catatan.trim(),
        },
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String?>> startTrip({
    required String kdPeminjaman,
    required String kdDriver,
    String? kdUser,
  }) async {
    if (kdPeminjaman.isEmpty) {
      return const DataResult.error('Nomor peminjaman tidak tersedia.');
    }

    try {
      await _client.post(
        endpoint,
        body: {
          'aksi': 'mulai',
          'kd_peminjaman': kdPeminjaman,
          'kd_driver': kdDriver,
          // Untuk motor tanpa driver, server memvalidasi lewat kd_user.
          'kd_user': (kdUser ?? '').trim(),
        },
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String?>> saveReceipt({
    String kdPeminjaman = '',
    String? kdPengisian,
    required String kdDriver,
    required String fotoStruk,
  }) async {
    final String kodePengisian = (kdPengisian ?? '').trim();
    if ((kdPeminjaman.trim().isEmpty && kodePengisian.isEmpty) ||
        fotoStruk.trim().isEmpty) {
      return const DataResult.error('Bukti struk wajib diisi.');
    }
    try {
      await _client.post(endpoint, body: {
        'aksi': 'simpan_struk',
        if (kdPeminjaman.trim().isNotEmpty) 'kd_peminjaman': kdPeminjaman.trim(),
        if (kodePengisian.isNotEmpty) 'kd_pengisian': kodePengisian,
        'kd_driver': kdDriver,
        'foto_struk': fotoStruk.trim(),
      });
      return const DataResult.success(null);
    } on ApiException catch (e) {
      if (e.message.toLowerCase().contains('aksi tidak dikenal')) {
        return DataResult.error(
          'Server (${ApiConfig.effectiveHost}) masih memakai alur_driver.php versi lama '
          'yang belum mendukung simpan_struk. Salin file server/php/alur_driver.php '
          'ke folder flutterpln_api/api/ di server agar foto struk tersimpan ke database.',
        );
      }
      return DataResult.error(e.message);
    }
  }

  @override
  Future<DataResult<String?>> completeTrip({
    required String kdPeminjaman,
    required String kdDriver,
    required double kmAwal,
    required double kmAkhir,
    required String tanggal,
    required String jam,
    String keterangan = '',
    String? fotoStruk,
    String? kdUser,
  }) async {
    if (kdPeminjaman.isEmpty) {
      return const DataResult.error('Nomor peminjaman tidak tersedia.');
    }
    if (kmAkhir < kmAwal) {
      return const DataResult.error(
        'Odometer akhir tidak boleh lebih kecil daripada odometer awal.',
      );
    }

    try {
      await _client.post(
        endpoint,
        body: {
          'aksi': 'selesai',
          'kd_peminjaman': kdPeminjaman,
          'kd_driver': kdDriver,
          // Untuk motor tanpa driver, server memvalidasi lewat kd_user.
          'kd_user': (kdUser ?? '').trim(),
          'km_awal': kmAwal,
          'km_akhir': kmAkhir,
          'tanggal_kembali': tanggal,
          'jam_kembali': jam,
          'keterangan': keterangan,
          if (fotoStruk != null && fotoStruk.isNotEmpty)
            'foto_struk': fotoStruk,
        },
      );

      return const DataResult.success(null);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  /// Mengubah satu baris `alur_driver.php` menjadi [FillingRequest].
  static FillingRequest parseRequest(Map<String, dynamic> json) {
    final String energi = _teks(json['energi'] ?? json['jenis_energi']);

    return FillingRequest(
      kdPengisian: _teks(json['kd_pengisian'] ?? json['id']),
      kdPeminjaman: _teks(json['kd_peminjaman']),
      kdKendaraan: _teks(json['kd_kendaraan'], '-'),
      kdDriver: _teks(json['kd_driver']),
      energi: EnergyKind.dariTeks(energi),
      status: FillingRequestStatusX.dariKode(
        _teks(json['status'] ?? json['status_kode']),
      ),
      jenisBbm: _teks(json['jenis_bbm']),
      indikator: _angka(json['indikator']),
      liter: _angka(json['liter']),
      kwh: _angka(json['kwh']),
      rupiah: int.tryParse('${json['rupiah'] ?? ''}'),
      catatan: _teks(json['catatan']),
      fotoIndikator: _teks(json['foto_indikator'] ?? json['foto']),
      fotoOdometer: _teks(json['foto_odometer']),
      fotoStruk: _teks(json['foto_struk']),
      foto: _teks(json['foto']),
      namaKendaraan: _teks(json['nama_kendaraan']),
      namaDriver: _teks(json['nama_driver']),
      namaPeminjam: _teks(json['nama_peminjam']),
      plat: _teks(json['plat']),
      tanggal: _teks(json['tanggal']),
      catatanAdmin: json['catatan_admin'] == null
          ? null
          : _teks(json['catatan_admin']),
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

double? _angka(Object? value) {
  if (value == null) {
    return null;
  }
  return double.tryParse('$value'.trim());
}

/// Bytes foto, dipakai saat memanggil service.
typedef FotoBytes = Uint8List;
