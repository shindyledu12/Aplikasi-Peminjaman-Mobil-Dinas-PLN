import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../utils/lingkungan.dart';

/// Bulan singkat yang dipakai tampilan tanggal, sama seperti data server.
const List<String> _bulanSingkat = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Mengubah [waktu] menjadi teks seperti "21 Sep 2026, 09:00".
String formatTanggalJam(DateTime waktu) {
  final String tanggal =
      '${waktu.day} ${_bulanSingkat[waktu.month - 1]} ${waktu.year}';
  final String jam =
      '${waktu.hour.toString().padLeft(2, '0')}:'
      '${waktu.minute.toString().padLeft(2, '0')}';

  return '$tanggal, $jam';
}

double _satuDesimal(double nilai) => (nilai * 10).roundToDouble() / 10;

/// Catatan perjalanan milik satu peminjaman, dibuat di perangkat saat user
/// menekan "Mulai Perjalanan".
///
/// Server belum punya tindakan "mulai perjalanan", jadi waktu berangkat dan
/// kilometer awal dicatat di sini. Dari catatan inilah aplikasi menghitung
/// jarak tempuh sampai perjalanan ditutup, sehingga KM Awal, KM Akhir, dan
/// jarak di halaman Penyelesaian Perjalanan terisi otomatis.
class CatatanPerjalanan {
  CatatanPerjalanan({
    required this.kdPeminjaman,
    required this.mulaiPada,
    required this.kmAwal,
    this.selesaiPada,
    this.kmAkhir,
    this.estimasiJarakKm,
  });

  factory CatatanPerjalanan.dariJson(Map<String, dynamic> json) {
    return CatatanPerjalanan(
      kdPeminjaman: '${json['kd_peminjaman'] ?? ''}',
      mulaiPada: DateTime.tryParse('${json['mulai_pada']}') ?? DateTime.now(),
      kmAwal: num.tryParse('${json['km_awal']}')?.toDouble() ?? 0,
      selesaiPada: DateTime.tryParse('${json['selesai_pada']}'),
      kmAkhir: num.tryParse('${json['km_akhir']}')?.toDouble(),
      estimasiJarakKm: num.tryParse('${json['estimasi_jarak_km'] ?? json['jarak_km']}')?.toDouble(),
    );
  }

  /// Perkiraan kecepatan rata-rata (km/jam) untuk menghitung jarak tempuh.
  ///
  /// Aplikasi belum terhubung GPS maupun sensor odometer, jadi jarak
  /// diperkirakan dari waktu berjalan dengan kecepatan rata-rata kendaraan.
  static const double kecepatanRataRata = 40;

  /// Nomor peminjaman tempat catatan ini disimpan.
  final String kdPeminjaman;

  /// Waktu user menekan "Mulai Perjalanan".
  final DateTime mulaiPada;

  /// Kilometer awal yang dibaca saat perjalanan dimulai.
  final double kmAwal;

  /// Waktu perjalanan ditutup; null selama masih berjalan.
  DateTime? selesaiPada;

  /// Kilometer akhir yang dibekukan saat perjalanan ditutup.
  double? kmAkhir;

  /// Perkiraan jarak rute (km) dari penjemputan ke tujuan.
  final double? estimasiJarakKm;

  /// True selama perjalanan belum ditutup.
  bool get sedangJalan => selesaiPada == null;

  /// Teks "21 Sep 2026, 09:00" untuk baris "Mulai Perjalanan".
  String get mulaiLabel => formatTanggalJam(mulaiPada);

  /// Perkiraan jarak tempuh dalam km, dibulatkan satu desimal.
  ///
  /// Jika estimasi rute atau odometer akhir tersedia, angka tersebut dipakai
  /// secara konsisten dan tidak berubah-ubah setiap detik.
  double jarak({DateTime? sampai}) {
    final double? akhir = kmAkhir;
    if (akhir != null) {
      final double selisih = akhir - kmAwal;
      return selisih > 0 ? _satuDesimal(selisih) : 0;
    }

    if (estimasiJarakKm != null && estimasiJarakKm! > 0) {
      return _satuDesimal(estimasiJarakKm!);
    }

    final DateTime batas = selesaiPada ?? sampai ?? DateTime.now();
    final int detik = batas.difference(mulaiPada).inSeconds;
    if (detik <= 0) {
      return 0;
    }

    return _satuDesimal(detik * kecepatanRataRata / 3600);
  }

  /// Kilometer akhir perkiraan pada waktu [sampai].
  double kmAkhirSekarang({DateTime? sampai}) =>
      _satuDesimal(kmAwal + jarak(sampai: sampai));

  Map<String, dynamic> toJson() => <String, dynamic>{
    'kd_peminjaman': kdPeminjaman,
    'mulai_pada': mulaiPada.toIso8601String(),
    'km_awal': kmAwal,
    if (selesaiPada != null) 'selesai_pada': selesaiPada!.toIso8601String(),
    if (kmAkhir != null) 'km_akhir': kmAkhir,
    if (estimasiJarakKm != null) 'estimasi_jarak_km': estimasiJarakKm,
  };
}

/// Penyimpanan catatan perjalanan milik satu [LoanState].
///
/// Isinya dijaga di memori supaya halaman bisa membacanya langsung, lalu
/// disalin ke berkas JSON di penyimpanan aplikasi supaya perjalanan yang
/// sedang berjalan tetap tercatat walau aplikasi ditutup.
///
/// Kalau penyimpanan tidak tersedia (misalnya saat widget test), catatan
/// tetap hidup di memori selama aplikasi berjalan.
class TripSessionStore {
  TripSessionStore({Future<File> Function()? sumberFile})
    : _sumberFile = sumberFile;

  final Map<String, CatatanPerjalanan> _catatan = <String, CatatanPerjalanan>{};

  /// Sumber berkas; null berarti memakai direktori dokumen aplikasi.
  final Future<File> Function()? _sumberFile;

  bool _sudahDimuat = false;

  /// True kalau isi berkas sudah dibaca ke memori.
  bool get sudahDimuat => _sudahDimuat;

  /// Membaca catatan dari berkas; hanya sekali jalan.
  ///
  /// Gagal membaca bukan error: catatan lama hanya hilang dari tampilan,
  /// tidak menghalangi halaman menampilkan peminjaman.
  Future<void> muat() async {
    if (_sudahDimuat) {
      return;
    }
    _sudahDimuat = true;

    try {
      final File? file = await _aksesFile();
      if (file == null || !await file.exists()) {
        return;
      }

      final Object? isi = jsonDecode(await file.readAsString());
      if (isi is! List) {
        return;
      }

      for (final Object? item in isi) {
        if (item is Map<String, dynamic>) {
          final CatatanPerjalanan catatan = CatatanPerjalanan.dariJson(item);
          if (catatan.kdPeminjaman.isNotEmpty) {
            _catatan[catatan.kdPeminjaman] = catatan;
          }
        }
      }
    } catch (_) {
      // Penyimpanan tidak tersedia; memori tetap dipakai.
    }
  }

  /// Membaca catatan tanpa menunggu berkas; memakai hasil [muat].
  CatatanPerjalanan? ambil(String kdPeminjaman) => _catatan[kdPeminjaman];

  /// True kalau peminjaman ini pernah ditekan "Mulai Perjalanan" dan belum
  /// ditutup.
  bool sedangJalan(String kdPeminjaman) =>
      _catatan[kdPeminjaman]?.sedangJalan ?? false;

  /// Mencatat awal perjalanan beserta kilometer awal.
  Future<CatatanPerjalanan> mulai({
    required String kdPeminjaman,
    required double kmAwal,
    DateTime? waktu,
    double? estimasiJarakKm,
  }) async {
    await muat();

    final CatatanPerjalanan catatan = CatatanPerjalanan(
      kdPeminjaman: kdPeminjaman,
      mulaiPada: waktu ?? DateTime.now(),
      kmAwal: kmAwal,
      estimasiJarakKm: estimasiJarakKm,
    );

    _catatan[kdPeminjaman] = catatan;
    await _simpan();

    return catatan;
  }

  /// Menyiapkan catatan kalau belum ada, dipakai halaman penyelesaian
  /// supaya kilometer selalu punya sumber walau perjalanan belum sempat
  /// ditekan "Mulai Perjalanan".
  Future<CatatanPerjalanan> siapkan({
    required String kdPeminjaman,
    required double kmAwal,
    double? estimasiJarakKm,
  }) async {
    await muat();

    return _catatan.putIfAbsent(
      kdPeminjaman,
      () => CatatanPerjalanan(
        kdPeminjaman: kdPeminjaman,
        mulaiPada: DateTime.now(),
        kmAwal: kmAwal,
        estimasiJarakKm: estimasiJarakKm,
      ),
    );
  }

  /// Membekukan kilometer akhir saat perjalanan ditutup.
  Future<void> tutup({
    required String kdPeminjaman,
    required double kmAkhir,
    DateTime? waktu,
  }) async {
    await muat();

    final CatatanPerjalanan? catatan = _catatan[kdPeminjaman];
    if (catatan == null) {
      return;
    }

    catatan.selesaiPada = waktu ?? DateTime.now();
    catatan.kmAkhir = kmAkhir;
    await _simpan();
  }

  /// Menghapus semua catatan; dipakai logout dan widget test.
  Future<void> reset() async {
    _catatan.clear();
    _sudahDimuat = false;

    try {
      final File? file = await _aksesFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Tidak ada berkas yang perlu dihapus.
    }
  }

  Future<void> _simpan() async {
    try {
      final File? file = await _aksesFile();
      if (file == null) {
        return;
      }

      await file.writeAsString(
        jsonEncode(_catatan.values.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Penyimpanan tidak tersedia; catatan tetap ada di memori.
    }
  }

  /// Berkas catatan; null kalau penyimpanan tidak bisa dipakai.
  ///
  /// Saat widget test penyimpanan langsung dilewati: plugin-nya tidak ada di
  /// sana dan future-nya tidak pernah selesai, sehingga pemuatan halaman jadi
  /// menggantung. Aplikasi asli tetap membaca dan menulis berkas.
  Future<File?> _aksesFile() async {
    if (dalamWidgetTest) {
      return null;
    }

    return _file().timeout(
      const Duration(seconds: 3),
      onTimeout: () => throw TimeoutException(
        'Penyimpanan catatan perjalanan tidak merespons.',
      ),
    );
  }

  Future<File> _file() async {
    final Future<File> Function()? sumber = _sumberFile;
    if (sumber != null) {
      return sumber();
    }

    final Directory dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}catatan_perjalanan.json');
  }
}
