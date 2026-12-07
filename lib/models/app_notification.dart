/// Jenis notifikasi, mengikuti nilai `tipe` yang dikirim `notifikasi.php`.
enum NotificationType {
  perjalananSelesai,
  perjalananSiap,
  pengajuanDisetujui,
  pengajuanDitolak,
  driverDitugaskan,
  penugasanDiubah,
  penugasanDibatalkan,
  pengisianDisetujui,
  pengisianDitolak,
}

extension NotificationTypeLabel on NotificationType {
  String get label => switch (this) {
    NotificationType.perjalananSelesai => 'Perjalanan Selesai',
    NotificationType.perjalananSiap => 'Perjalanan Siap Dimulai',
    NotificationType.pengajuanDisetujui => 'Pengajuan disetujui',
    NotificationType.pengajuanDitolak => 'Pengajuan ditolak',
    NotificationType.driverDitugaskan => 'Penugasan Baru',
    NotificationType.penugasanDiubah => 'Penugasan Diubah',
    NotificationType.penugasanDibatalkan => 'Penugasan Dibatalkan',
    NotificationType.pengisianDisetujui => 'Pengisian Disetujui',
    NotificationType.pengisianDitolak => 'Pengisian Ditolak',
  };

  /// Kategori notifikasi untuk filter di halaman Notifikasi.
  ///
  /// Dikelompokkan dari [NotificationType] supaya kategori selalu ikut
  /// konsisten dengan jenisnya — tidak ada daftar kategori yang terpisah dan
  /// bisa basi.
  NotificationCategory get kategori => switch (this) {
    // Penugasan: Admin menugaskan, mengubah, atau membatalkan tugas Driver.
    NotificationType.driverDitugaskan ||
    NotificationType.penugasanDiubah ||
    NotificationType.penugasanDibatalkan => NotificationCategory.penugasan,

    // Pengisian: keputusan atas pengajuan pengisian BBM atau daya.
    //
    // `pengisian_*` dikirim backend untuk pengajuan pengisian. `pengajuan_*`
    // ikut dikelompokkan ke sini karena itulah tipe keputusan yang benar-benar
    // dipakai backend saat ini; begitu backend mengirim tipe pengisian yang
    // eksplisit, `pengajuan_*` bisa dipindah tanpa mengubah halaman mana pun.
    NotificationType.pengisianDisetujui ||
    NotificationType.pengisianDitolak ||
    NotificationType.pengajuanDisetujui ||
    NotificationType.pengajuanDitolak => NotificationCategory.pengisian,

    // Perjalanan: status perjalanan berubah.
    NotificationType.perjalananSelesai ||
    NotificationType.perjalananSiap => NotificationCategory.perjalanan,
  };
}

/// Kategori notifikasi untuk tombol filter di halaman Notifikasi.
enum NotificationCategory { semua, penugasan, pengisian, perjalanan }

extension NotificationCategoryLabel on NotificationCategory {
  String get label => switch (this) {
    NotificationCategory.semua => 'Semua',
    NotificationCategory.penugasan => 'Penugasan',
    NotificationCategory.pengisian => 'Pengisian',
    NotificationCategory.perjalanan => 'Perjalanan',
  };
}

/// Informasi kendaraan yang ditampilkan pada halaman detail notifikasi.
class NotificationVehicle {
  const NotificationVehicle({
    required this.type,
    required this.plateNumber,
    required this.brand,
  });

  /// Contoh: "Mobil Dinas".
  final String type;
  final String plateNumber;

  /// Contoh: "Toyota Innova".
  final String brand;
}

/// Informasi driver yang ditugaskan.
class NotificationDriver {
  const NotificationDriver({
    required this.name,
    required this.phone,
    this.status = 'Tersedia',
    this.imageAsset,
  });

  final String name;
  final String phone;
  final String status;
  final String? imageAsset;
}

/// Rincian perjalanan untuk notifikasi Perjalanan Selesai.
class TravelDetail {
  const TravelDetail({
    required this.departAt,
    required this.arriveAt,
    required this.destination,
    required this.distance,
  });

  final String departAt;
  final String arriveAt;
  final String destination;
  final String distance;
}

/// Model notifikasi aplikasi.
///
/// Field wajibnya (id, type, title, description, time, isRead) mengikuti
/// kontrak API. Sisa field opsional hanya dipakai oleh halaman detail
/// sehingga model ini tetap aman kalau backend hanya mengirim field dasar.
///
/// `isRead` sengaja `bool` (bukan `final`) supaya bisa diubah secara lokal
/// saat notifikasi dibuka; nilainya disimpan juga di server supaya tetap
/// terbaca setelah aplikasi ditutup.
class AppNotification {
  AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.time,
    this.isRead = false,
    this.vehicle,
    this.driver,
    this.travel,
    this.destination,
    this.dateRange,
    this.createdAt,
    this.kdPeminjaman,
  });

  final String id;
  final NotificationType type;
  final String title;
  final String description;

  /// Waktu dalam format panjang dari server, mis.
  /// "19 Oct 2026 - 07.37 WIB". Dipakai kalau [waktuRelatif] tidak cocok.
  final String time;

  bool isRead;

  /// Data tambahan untuk halaman detail.
  final NotificationVehicle? vehicle;
  final NotificationDriver? driver;
  final TravelDetail? travel;
  final String? destination;
  final String? dateRange;

  /// Waktu dibuat notifikasi, dibaca dari `created_at`.
  ///
  /// Dipakai untuk mengurutkan dari yang terbaru dan untuk menulis waktu
  /// relatif ("Baru saja", "5 menit lalu"). Null kalau server tidak
  /// mengirimnya, lalu [waktuRelatif] jatuh ke [time].
  final DateTime? createdAt;

  /// Nomor peminjaman yang relatable dengan notifikasi ini (`PJM...`).
  ///
  /// Dipakai saat notifikasi ditekan untuk membuka detail penugasan atau
  /// perjalanan yang benar, bukan halaman generik.
  final String? kdPeminjaman;

  /// Kategori notifikasi, diturunkan dari [type].
  NotificationCategory get kategori => type.kategori;

  /// Teks waktu yang mudah dibaca: "Baru saja", "5 menit lalu", "2 jam
  /// lalu", "3 hari lalu", lalu tanggal lengkap untuk yang sudah lama.
  ///
  /// Kalau server tidak mengirim `created_at`, teks panjang dari server
  /// dipakai apa adanya supaya baris tetap punya waktu.
  String get waktuRelatif {
    final dibuat = createdAt;
    if (dibuat == null) {
      return time;
    }

    final selisih = DateTime.now().difference(dibuat);

    // Notifikasi yang dibuat di masa depan (selisih waktu server) tidak
    // boleh menghasilkan teks negatif.
    if (selisih.isNegative) {
      return 'Baru saja';
    }

    if (selisih.inMinutes < 1) {
      return 'Baru saja';
    }
    if (selisih.inHours < 1) {
      return '${selisih.inMinutes} menit lalu';
    }
    if (selisih.inDays < 1) {
      return '${selisih.inHours} jam lalu';
    }
    if (selisih.inDays < 7) {
      return '${selisih.inDays} hari lalu';
    }

    // Sudah lebih dari seminggu: tanggal dan jamnya lebih berguna daripada
    // "9 hari lalu".
    return _tanggalPanjang(dibuat);
  }

  /// Tanggal "dd MMM yyyy, HH.mm" memakai singkatan bulan yang dipakai
  /// seluruh aplikasi ini.
  static String _tanggalPanjang(DateTime waktu) {
    const List<String> bulan = [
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

    final String jam = waktu.hour.toString().padLeft(2, '0');
    final String menit = waktu.minute.toString().padLeft(2, '0');

    return '${waktu.day} ${bulan[waktu.month - 1]} ${waktu.year}, $jam.$menit';
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    description: description,
    time: time,
    isRead: isRead ?? this.isRead,
    vehicle: vehicle,
    driver: driver,
    travel: travel,
    destination: destination,
    dateRange: dateRange,
    createdAt: createdAt,
    kdPeminjaman: kdPeminjaman,
  );
}
