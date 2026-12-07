/// Status pengajuan pengisian BBM atau daya.
///
/// Kodenya mengikuti master `ref_status` di database, group `transaksi`:
/// `P` = Pengajuan, `D` = Disetujui, `S` = Selesai, `T` = Ditolak. Dengan
/// begitu panel admin dan aplikasi ini memakai kode yang sama.
enum FillingRequestStatus {
  /// `P` - menunggu persetujuan Admin.
  menunggu,

  /// `D` - disetujui, Driver boleh memulai perjalanan.
  disetujui,

  /// `S` - pengisian sudah diwujudkan, perjalanan ditutup.
  selesai,

  /// `T` - ditolak.
  ditolak,
}

extension FillingRequestStatusX on FillingRequestStatus {
  static FillingRequestStatus dariKode(String? kode) => switch (kode?.trim()) {
    'D' => FillingRequestStatus.disetujui,
    'S' => FillingRequestStatus.selesai,
    'T' => FillingRequestStatus.ditolak,
    _ => FillingRequestStatus.menunggu,
  };

  String get kode => switch (this) {
    FillingRequestStatus.menunggu => 'P',
    FillingRequestStatus.disetujui => 'D',
    FillingRequestStatus.selesai => 'S',
    FillingRequestStatus.ditolak => 'T',
  };

  String get label => switch (this) {
    FillingRequestStatus.menunggu => 'Menunggu Persetujuan',
    FillingRequestStatus.disetujui => 'Disetujui',
    FillingRequestStatus.selesai => 'Selesai',
    FillingRequestStatus.ditolak => 'Ditolak',
  };

  /// True kalau pengajuan sudah disetujui sehingga Driver boleh memulai
  /// perjalanan.
  ///
  /// Pengajuan yang masih menunggu atau ditolak tidak memenuhi syarat.
  bool get bolehMulaiPerjalanan => this == FillingRequestStatus.disetujui;
}

/// Jenis energi kendaraan, menentukan form mana yang dipakai Driver.
enum EnergyKind {
  /// Kendaraan bensin.
  bbm,

  /// Kendaraan listrik.
  listrik;

  static EnergyKind dariTeks(String? teks) =>
      (teks ?? '').toLowerCase().contains('listrik')
      ? EnergyKind.listrik
      : EnergyKind.bbm;

  String get label => switch (this) {
    EnergyKind.bbm => 'BBM',
    EnergyKind.listrik => 'Listrik',
  };
}

/// Jenis BBM dari master `dt_bbm`.
///
/// Master di server berisi PERTAMAX (BBM001) dan PERTALITE (BBM002). Nilai
/// pada kendaraan disimpan lebih pendek, misalnya "Pertam" atau "Pertal",
/// jadi dipetakan ke kode master di sini.
class JenisBbm {
  const JenisBbm({required this.kode, required this.nama, required this.harga});

  /// Kode master, mis. "BBM001".
  final String kode;

  /// Nama master, mis. "PERTAMAX".
  final String nama;

  /// Harga per liter.
  final int harga;

  /// Memetakan jenis BBM kendaraan ke master `dt_bbm`.
  ///
  /// Default-nya PERTAMAX, jadi pengajuan tetap punya jenis BBM yang valid
  /// walau data kendaraan tidak lengkap.
  static JenisBbm dariKendaraan(String jenisBbmKendaraan) {
    final String teks = jenisBbmKendaraan.trim().toLowerCase();

    if (teks.contains('pertalite') || teks.contains('pertal')) {
      return const JenisBbm(kode: 'BBM002', nama: 'PERTALITE', harga: 10000);
    }
    if (teks.contains('turbo')) {
      return const JenisBbm(
        kode: 'BBM003',
        nama: 'PERTAMAX TURBO',
        harga: 19600,
      );
    }
    return const JenisBbm(kode: 'BBM001', nama: 'PERTAMAX', harga: 15520);
  }
}

class FillingRequest {
  const FillingRequest({
    required this.kdPengisian,
    required this.kdPeminjaman,
    required this.kdKendaraan,
    required this.kdDriver,
    required this.energi,
    required this.status,
    this.kdBbm = '',
    this.kdTarif = '',
    this.jenisBbm = '',
    this.indikator,
    this.liter,
    this.kwh,
    this.rupiah,
    this.km,
    this.catatan = '',
    this.fotoIndikator,
    this.fotoOdometer,
    this.fotoStruk,
    this.foto,
    this.namaKendaraan,
    this.namaDriver,
    this.namaPeminjam,
    this.plat,
    this.tanggal = '',
    this.catatanAdmin,
  });

  /// Kode pengajuan, mis. `PGB202610190001`.
  final String kdPengisian;

  /// Nomor peminjaman yang dikaitkan; penghubung ke tugas Driver.
  final String kdPeminjaman;

  final String kdKendaraan;
  final String kdDriver;

  final EnergyKind energi;
  final FillingRequestStatus status;

  /// Kode master jenis BBM dari `dt_bbm`, mis. "BBM001".
  final String kdBbm;

  /// Kode tarif listrik dari `dt_tarif_listrik`, mis. "TARIF002".
  final String kdTarif;

  /// Jenis BBM, mis. "Pertal". Kosong untuk kendaraan listrik.
  final String jenisBbm;

  /// Indikator sisa BBM sebelum perjalanan, dalam persen.
  final double? indikator;

  /// Jumlah liter yang diajukan.
  final double? liter;

  /// Kebutuhan daya yang diajukan, dalam kWh.
  final double? kwh;

  /// Nominal rupiah transaksi.
  final int? rupiah;

  /// Jarak tempuh / Odometer saat pengisian.
  final double? km;

  final String catatan;

  /// Nama file bukti indikator di server, bukan path di perangkat.
  final String? fotoIndikator;

  /// Nama file foto odometer awal di server.
  final String? fotoOdometer;

  /// Nama file bukti struk, diisi saat perjalanan selesai.
  final String? fotoStruk;

  /// Nama file foto yang ditampilkan di tabel Admin.
  final String? foto;

  /// Nama kendaraan, mis. "Avanza".
  final String? namaKendaraan;

  /// Nama driver pengaju, untuk ditampilkan di sisi Admin.
  final String? namaDriver;

  /// Nama peminjam, untuk ditampilkan di sisi Admin.
  final String? namaPeminjam;

  /// Nomor polisi kendaraan, untuk ditampilkan di sisi Admin.
  final String? plat;

  final String tanggal;

  /// Catatan keputusan dari Admin.
  final String? catatanAdmin;

  /// True kalau pengajuan sudah punya foto bukti indikator.
  bool get punyaFotoIndikator =>
      fotoIndikator != null && fotoIndikator!.isNotEmpty;

  /// True kalau pengajuan sudah punya foto odometer awal.
  bool get punyaFotoOdometer =>
      fotoOdometer != null && fotoOdometer!.isNotEmpty;

  /// True kalau pengajuan sudah memiliki foto bukti struk pembelian.
  bool get punyaFotoStruk =>
      fotoStruk != null && fotoStruk!.trim().isNotEmpty;

  bool get disetujui => status.bolehMulaiPerjalanan;

  bool get ditolak => status == FillingRequestStatus.ditolak;

  bool get selesai => status == FillingRequestStatus.selesai;

  bool get isBbm => energi == EnergyKind.bbm;

  bool get isListrik => energi == EnergyKind.listrik;

  /// True jika pengisian dilakukan mandiri oleh Driver (tanpa peminjaman/penugasan Admin).
  bool get isMandiri =>
      kdPeminjaman.isEmpty ||
      kdPeminjaman == '-' ||
      kdPeminjaman.toUpperCase().contains('MANDIRI');

  bool get menunggu => status == FillingRequestStatus.menunggu;

  /// Kebutuhan yang diminta, mengikuti jenis energinya.
  double? get kebutuhan => energi == EnergyKind.listrik ? kwh : liter;

  String get satuanKebutuhan => energi == EnergyKind.listrik ? 'kWh' : 'liter';

  String get rupiahLabel {
    if (rupiah == null || rupiah == 0) {
      return '-';
    }
    final s = rupiah.toString();
    final buffer = StringBuffer('Rp ');
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  FillingRequest copyWith({
    FillingRequestStatus? status,
    String? tanggal,
    String? kdPengisian,
    String? catatanAdmin,
    String? fotoStruk,
  }) => FillingRequest(
    kdPengisian: kdPengisian ?? this.kdPengisian,
    kdPeminjaman: kdPeminjaman,
    kdKendaraan: kdKendaraan,
    kdDriver: kdDriver,
    energi: energi,
    status: status ?? this.status,
    jenisBbm: jenisBbm,
    kdBbm: kdBbm,
    kdTarif: kdTarif,
    indikator: indikator,
    liter: liter,
    kwh: kwh,
    rupiah: rupiah,
    km: km,
    catatan: catatan,
    fotoIndikator: fotoIndikator,
    fotoOdometer: fotoOdometer,
    fotoStruk: fotoStruk ?? this.fotoStruk,
    foto: foto,
    namaKendaraan: namaKendaraan,
    namaDriver: namaDriver,
    namaPeminjam: namaPeminjam,
    plat: plat,
    tanggal: tanggal ?? this.tanggal,
    catatanAdmin: catatanAdmin ?? this.catatanAdmin,
  );

  /// Bentuk JSON untuk disimpan di perangkat.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kd_pengisian': kdPengisian,
    'kd_peminjaman': kdPeminjaman,
    'kd_kendaraan': kdKendaraan,
    'kd_driver': kdDriver,
    'energi': energi.name,
    'status': status.kode,
    'jenis_bbm': jenisBbm,
    'kd_bbm': kdBbm,
    'kd_tarif': kdTarif,
    'indikator': indikator,
    'liter': liter,
    'kwh': kwh,
    'rupiah': rupiah,
    'km': km,
    'catatan': catatan,
    'foto_indikator': fotoIndikator,
    'foto_odometer': fotoOdometer,
    'foto_struk': fotoStruk,
    'foto': foto,
    'tanggal': tanggal,
  };

  /// Membaca kembali bentuk JSON dari [toJson].
  static FillingRequest fromJson(Map<String, dynamic> json) => FillingRequest(
    kdPengisian: '${json['kd_pengisian'] ?? ''}',
    kdPeminjaman: '${json['kd_peminjaman'] ?? ''}',
    kdKendaraan: '${json['kd_kendaraan'] ?? ''}',
    kdDriver: '${json['kd_driver'] ?? ''}',
    energi: EnergyKind.dariTeks('${json['energi'] ?? ''}'),
    status: FillingRequestStatusX.dariKode('${json['status'] ?? ''}'),
    jenisBbm: '${json['jenis_bbm'] ?? ''}',
    kdBbm: '${json['kd_bbm'] ?? ''}',
    kdTarif: '${json['kd_tarif'] ?? ''}',
    indikator: _angka(json['indikator']),
    liter: _angka(json['liter']),
    kwh: _angka(json['kwh']),
    rupiah: int.tryParse('${json['rupiah'] ?? ''}'),
    km: _angka(json['km']),
    catatan: '${json['catatan'] ?? ''}',
    fotoIndikator: _teks(json['foto_indikator']),
    fotoOdometer: _teks(json['foto_odometer']),
    fotoStruk: _teks(json['foto_struk']),
    foto: _teks(json['foto']),
    namaKendaraan: _teks(json['nama_kendaraan']),
    namaDriver: _teks(json['nama_driver']),
    namaPeminjam: _teks(json['nama_peminjam']),
    plat: _teks(json['plat']),
    tanggal: '${json['tanggal'] ?? ''}',
    catatanAdmin: json['catatan_admin'] == null ? null : _teks(json['catatan_admin']),
  );
}

String _teks(Object? value) {
  final String text = '$value'.trim();
  return (text.isEmpty || text == 'null') ? '' : text;
}

double? _angka(Object? value) {
  if (value == null) {
    return null;
  }
  return double.tryParse('$value'.trim());
}
