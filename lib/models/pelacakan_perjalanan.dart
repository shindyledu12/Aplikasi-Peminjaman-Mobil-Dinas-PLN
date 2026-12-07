import 'titik_lokasi.dart';

/// Status mentah `dt_perjalanan.status` yang dikirim backend pelacakan.
enum StatusPerjalananPeta { berangkat, selesai, belumMulai }

/// Satu titik jejak GPS kendaraan yang tersimpan di server.
class JejakKendaraan {
  const JejakKendaraan({required this.titik, required this.pada});

  final TitikLokasi titik;

  /// Waktu pencatatan dari server (bukan jam perangkat).
  final DateTime pada;
}

/// Ringkasan pelacakan satu peminjaman untuk halaman peta.
///
/// Dipakai Halaman Detail Perjalanan (User) dan halaman perjalanan Driver
/// sebagai satu-satunya sumber data peta. Semua nilai diambil dari
/// `pelacakan.php`, jadi User dan Driver selalu melihat data yang sama.
class PelacakanPerjalanan {
  const PelacakanPerjalanan({
    required this.kdPeminjaman,
    required this.statusPeminjaman,
    required this.statusPerjalanan,
    this.namaDriver,
    this.noTelpDriver,
    this.lokasiJemput,
    this.tujuan,
    this.jarakKm,
    this.jemput,
    this.tujuanTitik,
    this.posisiKendaraan,
    this.posisiDiperbarui,
    this.jamBerangkat,
    this.jamKembali,
    this.jejak = const <TitikLokasi>[],
  });

  final String kdPeminjaman;
  final String statusPeminjaman;

  /// 'BERANGKAT' | 'SELESAI' | null (perjalanan belum pernah dimulai).
  final StatusPerjalananPeta statusPerjalanan;

  final String? namaDriver;
  final String? noTelpDriver;
  final String? lokasiJemput;
  final String? tujuan;
  final double? jarakKm;

  /// Titik jemput & tujuan yang dipilih User saat pengajuan.
  final TitikLokasi? jemput;
  final TitikLokasi? tujuanTitik;

  /// Posisi kendaraan terakhir yang dikirim Driver. Null kalau Driver
  /// belum pernah mengirim lokasi (mis. sebelum berangkat).
  final TitikLokasi? posisiKendaraan;

  /// Waktu posisi terakhir dari server; null kalau belum ada posisi.
  final DateTime? posisiDiperbarui;

  final String? jamBerangkat;
  final String? jamKembali;

  /// Jejak GPS aktual: jalur yang benar-benar dilalui kendaraan, diurutkan
  /// dari awal perjalanan. Berbeda dengan rute rencana (hasil OSRM); kedua
  /// garis digambar dengan warna berbeda di peta.
  ///
  /// Kosong kalau Driver belum pernah mengirim lokasi.
  final List<TitikLokasi> jejak;

  bool get sedangBerjalan => statusPerjalanan == StatusPerjalananPeta.berangkat;
  bool get sudahSelesai => statusPerjalanan == StatusPerjalananPeta.selesai;

  /// Umur data posisi dalam detik, dihitung dari jam perangkat terhadap
  /// waktu pencatatan server. Null kalau belum ada posisi.
  ///
  /// Dipakai halaman peta menandai "posisi mungkin sudah tidak aktual"
  /// ketika Driver berhenti mengirim (mis. sinyal hilang).
  double? umurPosisiDetik({DateTime? sekarang}) {
    if (posisiDiperbarui == null) {
      return null;
    }
    final DateTime now = sekarang ?? DateTime.now();
    return now.difference(posisiDiperbarui!).inSeconds.toDouble();
  }

  /// Peta dianggap basi kalau posisi terakhir lebih lama dari [batasDetik].
  bool posisiBasi({int batasDetik = 60, DateTime? sekarang}) {
    final double? umur = umurPosisiDetik(sekarang: sekarang);
    return umur != null && umur > batasDetik;
  }

  /// Titik fokus peta: posisi kendaraan kalau ada, kalau tidak titik
  /// jemput, kalau itu pun tidak ada ya tujuan.
  TitikLokasi? get titikFokus =>
      posisiKendaraan ?? jemput ?? tujuanTitik;

  static TitikLokasi? _titik(dynamic lat, dynamic lng) {
    if (lat is! num || lng is! num) {
      return null;
    }
    return TitikLokasi(lat: lat.toDouble(), lng: lng.toDouble());
  }

  /// Membaca daftar jejak dari server: `[[lat, lng], [lat, lng], ...]`.
  ///
  /// Baris yang formatnya tidak terbaca dilewatkan begitu saja supaya satu
  /// titik rusak tidak menggugurkan seluruh jalur.
  static List<TitikLokasi> _jejakDari(dynamic nilai) {
    if (nilai is! List) {
      return const <TitikLokasi>[];
    }

    final List<TitikLokasi> hasil = <TitikLokasi>[];
    for (final dynamic titik in nilai) {
      if (titik is List &&
          titik.length >= 2 &&
          titik[0] is num &&
          titik[1] is num) {
        hasil.add(
          TitikLokasi(
            lat: (titik[0] as num).toDouble(),
            lng: (titik[1] as num).toDouble(),
          ),
        );
      }
    }
    return hasil;
  }

  static DateTime? _waktu(dynamic teks) {
    if (teks is! String || teks.isEmpty) {
      return null;
    }
    return DateTime.tryParse(teks);
  }

  static StatusPerjalananPeta _statusDari(dynamic teks) {
    switch ('$teks') {
      case 'BERANGKAT':
        return StatusPerjalananPeta.berangkat;
      case 'SELESAI':
        return StatusPerjalananPeta.selesai;
      default:
        return StatusPerjalananPeta.belumMulai;
    }
  }

  static PelacakanPerjalanan? dariJson(Map<String, dynamic>? json) {
    if (json == null) {
      return null;
    }
    final String kd = json['kd_peminjaman']?.toString() ?? '';
    if (kd.isEmpty) {
      return null;
    }

    return PelacakanPerjalanan(
      kdPeminjaman: kd,
      statusPeminjaman: json['status_peminjaman']?.toString() ?? '',
      statusPerjalanan: _statusDari(json['status_perjalanan']),
      namaDriver: json['nama_driver']?.toString(),
      noTelpDriver: json['no_telp_driver']?.toString(),
      lokasiJemput: json['lokasi_jemput']?.toString(),
      tujuan: json['tujuan']?.toString(),
      jarakKm: json['jarak_km'] is num
          ? (json['jarak_km'] as num).toDouble()
          : null,
      jemput: _titik(json['lat_jemput'], json['lng_jemput']),
      tujuanTitik: _titik(json['lat_tujuan'], json['lng_tujuan']),
      posisiKendaraan: _titik(json['lat_posisi'], json['lng_posisi']),
      posisiDiperbarui: _waktu(json['posisi_diperbarui']),
      jamBerangkat: json['jam_berangkat']?.toString(),
      jamKembali: json['jam_kembali']?.toString(),
      jejak: _jejakDari(json['jejak']),
    );
  }
}
