/// Status aktivitas pada halaman "Aktivitas Terakhir".
///
/// Mengikuti kode status di `dt_peminjaman`, sama seperti `UserLoanStatus`.
///
/// "Selesai" hanya muncul setelah perjalanan benar-benar ditutup, yaitu
/// setelah pengguna mengisi BBM atau Daya Listrik. Pengajuan yang baru
/// disetujui Admin berstatus "Disetujui", bukan "Selesai".
enum RecentActivityStatus {
  menunggu,
  antrean,
  disetujui,
  dalamPerjalanan,
  selesai,
  ditolak;

  /// Mengubah label dari server (`aktivitas.php`) menjadi enum.
  ///
  /// Label dari server lebih dipercaya daripada kode, supaya daftar status
  /// di aplikasi tidak jadi dua sumber kebenaran.
  static RecentActivityStatus fromLabel(String raw) =>
      switch (raw.trim().toLowerCase()) {
        'antrean' => RecentActivityStatus.antrean,
        'dalam perjalanan' ||
        'berjalan' ||
        'berangkat' => RecentActivityStatus.dalamPerjalanan,
        'disetujui' || 'dipinjam' || 'd' => RecentActivityStatus.disetujui,
        'selesai' || 's' => RecentActivityStatus.selesai,
        'ditolak' || 't' || 'r' => RecentActivityStatus.ditolak,
        _ => RecentActivityStatus.menunggu,
      };
}

extension RecentActivityStatusLabel on RecentActivityStatus {
  String get label => switch (this) {
    RecentActivityStatus.menunggu => 'Menunggu',
    RecentActivityStatus.antrean => 'Antrean',
    RecentActivityStatus.disetujui => 'Disetujui',
    RecentActivityStatus.dalamPerjalanan => 'Dalam Perjalanan',
    RecentActivityStatus.selesai => 'Selesai',
    RecentActivityStatus.ditolak => 'Ditolak',
  };

  /// True kalau perjalanan sudah benar-benar ditutup.
  ///
  /// Dipakai untuk menentukan halaman tujuan saat baris aktivitas diketuk:
  /// yang sudah selesai membuka Detail Perjalanan, selain itu membuka
  /// Antrean Saya supaya pengguna tahu alurnya sampai mana.
  bool get perjalananDitutup => this == RecentActivityStatus.selesai;
}

/// Jenis kendaraan pada baris aktivitas, dipakai untuk memilih ikon.
enum RecentActivityJenis { mobil, motor }

/// Jenis aktivitas di daftar "Aktivitas Terakhir".
///
/// Selain peminjaman kendaraan (`dt_peminjaman`), daftar ini juga berisi
/// pengisian BBM (`dt_transaksi_bbm`) dan pengisian daya listrik
/// (`dt_transaksi_charging`) supaya tampilan sama dengan isi database.
enum RecentActivityJenisAktivitas {
  peminjaman,
  bbm,
  listrik;

  /// Mengubah kode dari server (`aktivitas.php`) menjadi enum.
  ///
  /// Nilai lama yang belum mengirim `kind` tetap dianggap peminjaman, jadi
  /// balasan server lama tidak membuat daftar jadi rusak.
  static RecentActivityJenisAktivitas fromLabel(String raw) =>
      switch (raw.trim().toLowerCase()) {
        'bbm' => RecentActivityJenisAktivitas.bbm,
        'listrik' => RecentActivityJenisAktivitas.listrik,
        _ => RecentActivityJenisAktivitas.peminjaman,
      };

  /// Nama singkat untuk baris aktivitas.
  String get label => switch (this) {
    RecentActivityJenisAktivitas.peminjaman => 'Peminjaman',
    RecentActivityJenisAktivitas.bbm => 'Pengisian BBM',
    RecentActivityJenisAktivitas.listrik => 'Pengisian Listrik',
  };
}

/// Satu baris aktivitas peminjaman kendaraan, pengisian BBM, atau
/// pengisian daya listrik.
class RecentActivity {
  const RecentActivity({
    required this.vehicleName,
    required this.dateTime,
    required this.status,
    this.id = '',
    this.plateNumber = '-',
    this.destination = '-',
    this.jenis = RecentActivityJenis.mobil,
    this.jenisAktivitas = RecentActivityJenisAktivitas.peminjaman,
    this.detail = '',
    this.kdKendaraan = '',
  });

  /// Nomor peminjaman dari `dt_peminjaman`, dipakai untuk membuka
  /// halaman tujuan saat baris diketuk.
  ///
  /// Untuk pengisian BBM/listrik, isinya kode transaksinya
  /// (`TRX001`, `CHG20261013003`); kode itu tidak punya halaman tujuan.
  final String id;

  final String vehicleName;
  final String dateTime;
  final RecentActivityStatus status;

  /// Nomor plat, dipakai sebagai informasi tambahan di baris.
  final String plateNumber;

  /// Tujuan peminjaman.
  final String destination;

  final RecentActivityJenis jenis;

  /// Jenis aktivitas baris ini: peminjaman, pengisian BBM, atau
  /// pengisian daya listrik.
  final RecentActivityJenisAktivitas jenisAktivitas;

  /// Ringkasan tambahan dari server, mis.
  /// "Pengisian PERTAMAX 10 L (Rp155.200)".
  ///
  /// Hanya diisi untuk pengisian BBM dan daya listrik; baris peminjaman
  /// memakai [destination] untuk tujuannya.
  final String detail;

  /// Kode kendaraan pemilik transaksi dari `dt_kendaraan` (`MT01`, `M003`).
  ///
  /// Hanya diisi untuk pengisian BBM/daya listrik. Isinya kode yang
  /// tercatat pada transaksinya, jadi tetap terbaca walau kendaraannya
  /// sudah dihapus dari `dt_kendaraan`. Dipakai sebagai filter riwayat
  /// supaya ketukan baris hanya membuka riwayat kendaraan itu sendiri —
  /// bukan seluruh riwayat BBM/listrik semua kendaraan.
  final String kdKendaraan;

  /// True kalau baris ini peminjaman kendaraan, yang punya halaman tujuan
  /// (Antrean Saya atau Detail Perjalanan).
  ///
  /// Dipakai Beranda: baris peminjaman tetap bisa diketuk walaupun nomor
  /// peminjamannya kosong, karena di sana tujuannya selalu Antrean Saya
  /// milik user yang sedang login.
  bool get peminjaman =>
      jenisAktivitas == RecentActivityJenisAktivitas.peminjaman;

  /// True kalau baris peminjaman ini bisa dibuka memakai nomornya.
  ///
  /// Hanya peminjaman yang membuka Antrean Saya atau Detail Perjalanan, dan
  /// keduanya butuh nomor. Baris pengisian BBM/daya listrik sengaja tetap
  /// false: tujuan ketukannya Riwayat Kendaraan pada sub-tab yang sesuai,
  /// yang tidak membutuhkan nomor peminjaman sama sekali (lihat
  /// pemakaian `jenisAktivitas` di halaman aktivitas).
  bool get bisaDibuka => peminjaman && id.isNotEmpty;

  /// Nama kendaraan ditambah nomor plat supaya mobil dan motor mudah dibedakan,
  /// mis. "Toyota Avanza (AA 0989 BB)".
  String get namaLengkap => '$vehicleName ($plateNumber)';

  /// Nama kendaraan untuk banner "Riwayat khusus kendaraan: ...".
  ///
  /// Plat ikut ditampilkan bila tersedia; kendaraan yang sudah dihapus dari
  /// `dt_kendaraan` (plat "-") cukup namanya saja.
  String get labelKendaraan {
    final nama = vehicleName.trim();
    final plat = plateNumber.trim();

    if (plat.isEmpty || plat == '-') {
      return nama;
    }
    return '$nama ($plat)';
  }
}

/// Aktivitas yang dikelompokkan per tanggal, mis. "Hari ini, 12 Apr 2026".
class RecentActivityGroup {
  const RecentActivityGroup({required this.title, required this.items});

  final String title;
  final List<RecentActivity> items;
}
