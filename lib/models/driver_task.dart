import 'fueling_request.dart';
import 'vehicle.dart';

/// Status peminjaman di `dt_peminjaman.status`.
///
/// Nilainya diambil apa adanya dari backend. `T` (ditolak) dan `S` (selesai)
/// adalah keputusan akhir sehingga tidak lagi menjadi pekerjaan Driver yang
/// sedang berjalan.
enum LoanStatusKode {
  /// `P` - menunggu persetujuan Admin.
  menunggu,

  /// `D` - disetujui, perjalanan boleh dijalankan.
  disetujui,

  /// `S` - selesai.
  selesai,

  /// `T` - ditolak.
  ditolak,
}

extension LoanStatusKodeX on LoanStatusKode {
  /// Mengubah kode dari database menjadi enum.
  ///
  /// Kode yang tidak dikenal menghasilkan [LoanStatusKode.menunggu], sehingga
  /// halaman tetap tampil tetapi nilainya tidak pernah dianggap sebagai tugas
  /// yang boleh dijalankan.
  static LoanStatusKode dariKode(String? kode) => switch (kode?.trim()) {
    'D' => LoanStatusKode.disetujui,
    'S' => LoanStatusKode.selesai,
    'T' => LoanStatusKode.ditolak,
    _ => LoanStatusKode.menunggu,
  };

  String get kode => switch (this) {
    LoanStatusKode.menunggu => 'P',
    LoanStatusKode.disetujui => 'D',
    LoanStatusKode.selesai => 'S',
    LoanStatusKode.ditolak => 'T',
  };

  String get label => switch (this) {
    LoanStatusKode.menunggu => 'Menunggu Persetujuan',
    LoanStatusKode.disetujui => 'Disetujui',
    LoanStatusKode.selesai => 'Selesai',
    LoanStatusKode.ditolak => 'Ditolak',
  };
}

/// Status perjalanan di `dt_perjalanan.status`.
///
/// `BERANGKAT` adalah nilai bawaan di database, jadi status "sedang berjalan"
/// sudah tersedia dan tidak perlu kolom atau status baru.
enum TripStatus { berjalan, selesai }

extension TripStatusX on TripStatus {
  static TripStatus dariKode(String? kode) =>
      (kode ?? '').trim().toUpperCase() == 'SELESAI'
      ? TripStatus.selesai
      : TripStatus.berjalan;

  String get label => switch (this) {
    TripStatus.berjalan => 'Perjalanan Berlangsung',
    TripStatus.selesai => 'Perjalanan Selesai',
  };
}

/// Tahap pekerjaan Driver untuk satu penugasan.
///
/// Tahap dihitung dari data nyata - persetujuan Driver, isi pengajuan
/// pengisian, dan status perjalanan - bukan dari urutan klik di aplikasi,
/// sehingga Driver, User, dan Admin melihat tahap yang sama.
enum DriverTaskStage {
  /// Admin sudah menyetujui peminjaman, tetapi Driver belum menerimanya.
  ///
  /// Tahap ini muncul tepat setelah Admin menyetujui. Perjalanan belum boleh
  /// dimulai sebelum Driver menerima penugasannya.
  menungguPersetujuanDriver,

  /// Driver sudah menerima tugas, tetapi belum mengajukan kebutuhan
  /// pengisian.
  perluPengisian,

  /// Pengajuan pengisian sudah dikirim dan menunggu keputusan Admin.
  menungguPersetujuanPengisian,

  /// Semua syarat terpenuhi, Driver boleh memulai perjalanan.
  siapBerangkat,

  /// Perjalanan sedang berjalan.
  sedangBerjalan,

  /// Perjalanan sudah selesai.
  selesai,
}

extension DriverTaskStageX on DriverTaskStage {
  String get label => switch (this) {
    DriverTaskStage.menungguPersetujuanDriver => 'Menunggu Persetujuan Driver',
    DriverTaskStage.perluPengisian => 'Perlu Pengisian',
    DriverTaskStage.menungguPersetujuanPengisian =>
      'Menunggu Persetujuan Pengisian',
    DriverTaskStage.siapBerangkat => 'Siap Berangkat',
    DriverTaskStage.sedangBerjalan => 'Perjalanan Berlangsung',
    DriverTaskStage.selesai => 'Tugas Selesai',
  };

  /// Ringkasan singkat untuk kartu status di Beranda.
  String get ringkas => switch (this) {
    DriverTaskStage.menungguPersetujuanDriver => 'Menunggu persetujuan Anda',
    DriverTaskStage.perluPengisian => 'Perlu ajukan pengisian',
    DriverTaskStage.menungguPersetujuanPengisian =>
      'Pengisian menunggu persetujuan',
    DriverTaskStage.siapBerangkat => 'Siap berangkat',
    DriverTaskStage.sedangBerjalan => 'Perjalanan berlangsung',
    DriverTaskStage.selesai => 'Tugas selesai',
  };

  /// True kalau Driver sudah menerima penugasannya.
  bool get driverSudahMenerima =>
      this != DriverTaskStage.menungguPersetujuanDriver;
}

/// Catatan perjalanan dari `dt_perjalanan`.
///
/// Objek ini hanya dibuat bila barisnya benar-benar ada, jadi `null` berarti
/// perjalanan belum pernah dimulai.
class DriverTrip {
  const DriverTrip({
    required this.kdPerjalanan,
    required this.status,
    this.kmAwal,
    this.kmAkhir,
    this.tanggalBerangkat,
    this.jamBerangkat,
    this.tanggalKembali,
    this.jamKembali,
    this.keterangan,
  });

  final String kdPerjalanan;
  final TripStatus status;

  /// Odometer saat berangkat; null kalau belum diisi.
  final double? kmAwal;

  /// Odometer saat kembali; null kalau belum diisi.
  final double? kmAkhir;

  final String? tanggalBerangkat;
  final String? jamBerangkat;
  final String? tanggalKembali;
  final String? jamKembali;
  final String? keterangan;

  bool get sedangBerjalan => status == TripStatus.berjalan;

  bool get selesai => status == TripStatus.selesai;

  /// Jarak tempuh = odometer akhir dikurangi odometer awal.
  ///
  /// Null kalau salah satunya belum diisi, supaya Driver tidak melihat angka
  /// yang dihitung dari data yang belum ada.
  double? get jarakTempuh {
    final double? awal = kmAwal;
    final double? akhir = kmAkhir;
    if (awal == null || akhir == null) {
      return null;
    }
    return akhir - awal;
  }

  String get waktuMulai {
    final String tanggal = tanggalBerangkat ?? '-';
    final String jam = jamBerangkat ?? '-';
    return '$tanggal, $jam';
  }

  String get waktuSelesai {
    final String tanggal = tanggalKembali ?? '-';
    final String jam = jamKembali ?? '-';
    return '$tanggal, $jam';
  }
}

/// Satu penugasan kendaraan milik Driver yang sedang login.
///
/// Datanya dibaca dari `peminjaman.php` lalu disaring memakai `kd_driver`
/// milik akun yang login, sehingga Driver hanya melihat penugasan miliknya
/// sendiri dan bukan seluruh kendaraan.
class DriverTask {
  const DriverTask({
    required this.kdPeminjaman,
    required this.borrowerName,
    required this.borrowerPhone,
    required this.vehicleCode,
    required this.vehicleName,
    required this.plateNumber,
    required this.vehicleType,
    required this.kdDriver,
    required this.driverName,
    required this.startDate,
    required this.startTime,
    required this.returnDate,
    required this.returnTime,
    required this.tujuan,
    required this.keperluan,
    required this.jumlahPenumpang,
    required this.status,
    required this.statusKode,
    this.perjalanan,
    this.kapasitas,
    this.jenisBbmKendaraan = '',
    this.catatan,
    this.accDriver = false,

    // Data tambahan untuk form penugasan Driver.
    this.jenisTugas = '',
    this.lokasiJemput = '',
    this.jarakKm,
    this.jamMulai = '',
    this.jamSelesai = '',
    this.namaPeminjam = '',
    this.telpPeminjam = '',
    this.namaDriver = '',
    this.telpDriver = '',
    this.namaKendaraan = '',
    this.plat = '',
    this.jenisKendaraan = '',
    this.fotoKendaraan = '',
    this.tanggalMulai = '',
    this.tanggalSelesai = '',
  });

  /// Nomor peminjaman; penghubung ke perjalanan, pengajuan pengisian, dan
  /// notifikasi.
  final String kdPeminjaman;

  final String borrowerName;
  final String borrowerPhone;

  final String vehicleCode;
  final String vehicleName;
  final String plateNumber;
  final VehicleType vehicleType;
  final int? kapasitas;

  /// Kode driver dari `dt_driver` yang ditugaskan untuk penugasan ini.
  final String kdDriver;
  final String driverName;

  final String startDate;
  final String startTime;
  final String returnDate;
  final String returnTime;

  final String tujuan;
  final String keperluan;
  final int? jumlahPenumpang;

  /// Label status dari backend, mis. "disetujui".
  final String status;

  /// Status peminjaman yang sudah dipetakan ke enum.
  final LoanStatusKode statusKode;

  /// Catatan perjalanan; null kalau belum ada baris `dt_perjalanan`.
  final DriverTrip? perjalanan;

  /// Jenis BBM dari konfigurasi kendaraan, mis. "Pertal".
  final String jenisBbmKendaraan;

  final String? catatan;

  /// True kalau Driver sudah menerima penugasannya.
  ///
  /// Disimpan di `dt_peminjaman.acc_driver`. Peminjaman yang disetujui Admin
  /// belum otomatis boleh dijalankan: Driver harus menerimanya lebih dulu,
  /// sehingga ada persetujuan dari kedua pihak.
  final bool accDriver;

  /// Jenis tugas, mis. "Pengantaran Dokumen".
  final String jenisTugas;

  /// Titik awal perjalanan, mis. "UP3 Magelang".
  final String lokasiJemput;

  /// Perkiraan jarak tempuh dalam kilometer.
  ///
  /// Dihitung User dari titik jemput ke tujuan, lalu dipakai Driver sebagai
  /// panduan jumlah pengisian.
  final double? jarakKm;

  /// Jam rencana mulai, mis. "08:00".
  final String jamMulai;

  /// Jam rencana selesai, mis. "10:00".
  final String jamSelesai;

  /// Nama peminjam yang akan memakai kendaraan.
  final String namaPeminjam;

  /// Nomor telepon peminjam.
  final String telpPeminjam;

  /// Nama driver yang ditugaskan.
  final String namaDriver;

  /// Nomor telepon driver.
  final String telpDriver;

  /// Nama kendaraan yang dipakai.
  final String namaKendaraan;

  /// Nomor polisi kendaraan.
  final String plat;

  /// Jenis kendaraan: "mobil" atau "motor".
  final String jenisKendaraan;

  /// Lokasi foto kendaraan di server.
  final String fotoKendaraan;

  /// Tanggal mulai rencana.
  final String tanggalMulai;

  /// Tanggal selesai rencana.
  final String tanggalSelesai;

  /// Jadwal singkat: "16 Oct 2026, 14:36".
  String get jadwalMulai => '$startDate, $startTime';

  String get jadwalSelesai => '$returnDate, $returnTime';

  /// True kalau peminjaman sudah selesai.
  bool get sudahSelesai => statusKode == LoanStatusKode.selesai;

  /// True kalau peminjaman ditolak sehingga bukan tugas Driver lagi.
  bool get ditolak => statusKode == LoanStatusKode.ditolak;

  /// True kalau perjalanan sedang berjalan.
  bool get sedangBerjalan => perjalanan?.sedangBerjalan ?? false;

  /// True kalau tugas selesai dan tidak perlu dikerjakan lagi.
  bool get riwayat =>
      statusKode == LoanStatusKode.selesai || (perjalanan?.selesai ?? false);

  /// True kalau peminjaman sudah disetujui sehingga Driver boleh bekerja.
  bool get bolehDikerjakan => statusKode == LoanStatusKode.disetujui;

  /// True kalau penugasan ini memang milik [kdDriverAktif].
  ///
  /// Penjaga tambahan di sisi aplikasi: baris tanpa `kd_driver` tidak boleh
  /// pernah tampil sebagai tugas Driver.
  bool milik(String kdDriverAktif) =>
      kdDriver.isNotEmpty && kdDriver == kdDriverAktif;

  /// True kalau kendaraan ini pakai listrik, bukan BBM.
  ///
  /// Sumbernya `dt_kendaraan.jenis_bbm`. Kendaraan listrik adalah yang
  /// `jenis_bbm`-nya kosong: `dt_transaksi_bbm` dipakai untuk kendaraan
  /// bensin (Pertamax/Pertalite), dan `dt_transaksi_charging` untuk
  /// kendaraan listrik.
  bool get listrik => jenisBbmKendaraan.trim().isEmpty;

  /// Jenis energi kendaraan: BBM atau listrik.
  ///
  /// Mengembalikan null kalau jenisnya belum diketahui.
  EnergyKind? get energi {
    if (jenisBbmKendaraan.trim().isEmpty) {
      return EnergyKind.listrik;
    }
    return EnergyKind.bbm;
  }

  bool get isMobil => vehicleType == VehicleType.mobil;

  Vehicle get vehicle => Vehicle(
    name: vehicleName,
    code: vehicleCode,
    plateNumber: plateNumber,
    type: vehicleType,
    status: sudahSelesai || riwayat
        ? VehicleStatus.tersedia
        : VehicleStatus.digunakan,
    imageAsset: isMobil ? 'assets/img/mobil.png' : 'assets/img/motor.jpeg',
    capacity: kapasitas,
  );

  /// Salinan dengan bagian yang diubah.
  ///
  /// Dipakai ketika progres Driver disimpan di perangkat dulu, lalu digabung
  /// dengan data dari server.
  DriverTask copyWith({bool? accDriver, DriverTrip? perjalanan}) => DriverTask(
    kdPeminjaman: kdPeminjaman,
    borrowerName: borrowerName,
    borrowerPhone: borrowerPhone,
    vehicleCode: vehicleCode,
    vehicleName: vehicleName,
    plateNumber: plateNumber,
    vehicleType: vehicleType,
    kdDriver: kdDriver,
    driverName: driverName,
    startDate: startDate,
    startTime: startTime,
    returnDate: returnDate,
    returnTime: returnTime,
    tujuan: tujuan,
    keperluan: keperluan,
    jumlahPenumpang: jumlahPenumpang,
    status: status,
    statusKode: statusKode,
    perjalanan: perjalanan ?? this.perjalanan,
    kapasitas: kapasitas,
    jenisBbmKendaraan: jenisBbmKendaraan,
    catatan: catatan,
    accDriver: accDriver ?? this.accDriver,
    jenisTugas: jenisTugas,
    lokasiJemput: lokasiJemput,
    jarakKm: jarakKm,
    jamMulai: jamMulai,
    jamSelesai: jamSelesai,
    namaPeminjam: namaPeminjam,
    telpPeminjam: telpPeminjam,
    namaDriver: namaDriver,
    telpDriver: telpDriver,
    namaKendaraan: namaKendaraan,
    plat: plat,
    jenisKendaraan: jenisKendaraan,
    fotoKendaraan: fotoKendaraan,
    tanggalMulai: tanggalMulai,
    tanggalSelesai: tanggalSelesai,
  );

  /// Membaca satu baris dari `alur_driver.php?aksi=tugas`.
  static DriverTask dariJson(Map<String, dynamic> json) {
    final String kdPeminjaman = _teks(json['kd_peminjaman']);

    DriverTrip? perjalanan;
    final String kdPerjalanan = _teks(json['kd_perjalanan']);
    if (kdPerjalanan.isNotEmpty) {
      perjalanan = DriverTrip(
        kdPerjalanan: kdPerjalanan,
        status: TripStatusX.dariKode(_teks(json['status_perjalanan'])),
        kmAwal: _angka(json['km_awal']),
        kmAkhir: _angka(json['km_akhir']),
        tanggalBerangkat: _teks(json['tanggal_berangkat']),
        jamBerangkat: _teks(json['jam_berangkat']),
        tanggalKembali: _teks(json['tanggal_kembali']),
        jamKembali: _teks(json['jam_kembali']),
      );
    }

    return DriverTask(
      kdPeminjaman: kdPeminjaman,
      borrowerName: _teks(json['nama_peminjam']),
      borrowerPhone: _teks(json['telp_peminjam']),
      vehicleCode: _teks(json['kd_kendaraan']),
      vehicleName: _teks(json['nama_kendaraan']),
      plateNumber: _teks(json['plat']),
      vehicleType: _teks(json['jenis_kendaraan']) == 'motor'
          ? VehicleType.motor
          : VehicleType.mobil,
      kdDriver: _teks(json['kd_driver']),
      driverName: _teks(json['nama_driver']),
      startDate: _teks(json['tanggal_mulai']),
      startTime: _teks(json['jam_mulai']),
      returnDate: _teks(json['tanggal_selesai']),
      returnTime: _teks(json['jam_selesai']),
      tujuan: _teks(json['tujuan']),
      keperluan: _teks(json['keperluan']),
      jumlahPenumpang: _jumlahPenumpang(json['jumlah_penumpang']),
      status: _teks(json['status']),
      statusKode: LoanStatusKodeX.dariKode(_teks(json['status'])),
      perjalanan: perjalanan,
      kapasitas: _jumlahPenumpang(json['kapasitas']),
      jenisBbmKendaraan: _teks(json['jenis_bbm']),
      catatan: _teks(json['catatan']),
      accDriver: _teks(json['acc_driver']) == 'D',
      jenisTugas: _teks(json['jenis_tugas']),
      lokasiJemput: _teks(json['lokasi_jemput']),
      jarakKm: _angka(json['jarak_km']),
      jamMulai: _teks(json['jam_mulai']),
      jamSelesai: _teks(json['jam_selesai']),
      namaPeminjam: _teks(json['nama_peminjam']),
      telpPeminjam: _teks(json['telp_peminjam']),
      namaDriver: _teks(json['nama_driver']),
      telpDriver: _teks(json['telp_driver']),
      namaKendaraan: _teks(json['nama_kendaraan']),
      plat: _teks(json['plat']),
      jenisKendaraan: _teks(json['jenis_kendaraan']),
      fotoKendaraan: _teks(json['foto_kendaraan']),
      tanggalMulai: _teks(json['tanggal_mulai']),
      tanggalSelesai: _teks(json['tanggal_selesai']),
    );
  }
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

int? _jumlahPenumpang(Object? value) {
  if (value == null) {
    return null;
  }
  return int.tryParse('$value'.trim());
}
