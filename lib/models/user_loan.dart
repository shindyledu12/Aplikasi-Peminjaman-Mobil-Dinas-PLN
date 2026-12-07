import 'vehicle.dart';

/// Status peminjaman milik user, mengikuti kode di `dt_peminjaman.status`.
///
/// Penting: kode `D` berarti **Disetujui**, bukan Selesai. Perjalanan baru
/// ditandai selesai (`S`) setelah user mengisi BBM atau Daya Listrik.
enum UserLoanStatus {
  /// `P` - menunggu persetujuan atasan.
  menunggu,

  /// `A` - disetujui dan sedang di antrean pengambilan kendaraan.
  ///
  /// Kode ini belum dipakai di database sekarang, tapi tetap disimpan
  /// supaya tidak error kalau Admin menambahkannya nanti.
  antrean,

  /// `D` - sudah disetujui Admin, kendaraan sedang dipinjam user.
  ///
  /// Status ini BUKAN "selesai". Perjalanan baru dianggap selesai setelah
  /// user mengisi BBM atau Daya Listrik, dan server mengubah kodenya jadi `S`.
  berjalan,

  /// `S` - selesai, kendaraan sudah dikembalikan.
  selesai,

  /// `T` - ditolak.
  ditolak;

  /// Mengubah kode database menjadi enum.
  ///
  /// Kode yang dipakai `peminjaman.php`: `P` menunggu, `D` disetujui dan
  /// sedang berjalan, `S` selesai, `T` ditolak.
  ///
  /// Kalau server mengirim label (`disetujui`, `selesai`, `ditolak`) label itu
  /// yang dipakai lebih dulu, supaya daftar kode tidak jadi dua sumber
  /// kebenaran. Kode yang tidak dikenali dibaca sebagai [menunggu].
  static UserLoanStatus fromKode(Object? kode, {Object? label}) {
    switch ('${label ?? ''}'.trim().toLowerCase()) {
      case 'antrean':
        return UserLoanStatus.antrean;
      case 'disetujui':
      case 'dipinjam':
        return UserLoanStatus.berjalan;
      case 'selesai':
        return UserLoanStatus.selesai;
      case 'ditolak':
        return UserLoanStatus.ditolak;
    }

    switch ('${kode ?? ''}'.trim().toUpperCase()) {
      case 'D':
        return UserLoanStatus.berjalan;
      case 'S':
        return UserLoanStatus.selesai;
      case 'T':
      case 'R':
        return UserLoanStatus.ditolak;
      default:
        return UserLoanStatus.menunggu;
    }
  }
}

/// Status pengisian BBM/listrik untuk peminjaman tanpa driver (motor).
///
/// Nilainya datang dari `peminjaman.php` (`statusPengisian`). Peminjaman
/// berdriver tidak memakai field ini untuk gerbang mulai (driver wajib
/// mengisi pengisian lewat alurnya sendiri), jadi nilainya `tidakAda`.
enum StatusPengisian {
  /// Tidak ada pengajuan pengisian — user memilih melewati (skip).
  tidakAda,

  /// Ada pengajuan yang masih menunggu persetujuan Admin; mulai diblokir.
  menunggu,

  /// Pengajuan sudah disetujui Admin; mulai diizinkan.
  disetujui,

  /// Pengisian sudah benar-benar selesai (terlampir struk).
  selesai,

  /// Pengajuan ditolak Admin; user boleh mengajukan ulang atau skip.
  ditolak;

  static StatusPengisian fromKode(Object? kode) {
    switch ('${kode ?? ''}'.trim().toLowerCase()) {
      case 'menunggu':
        return StatusPengisian.menunggu;
      case 'disetujui':
        return StatusPengisian.disetujui;
      case 'selesai':
        return StatusPengisian.selesai;
      case 'ditolak':
        return StatusPengisian.ditolak;
      default:
        return StatusPengisian.tidakAda;
    }
  }
}

extension UserLoanStatusLabel on UserLoanStatus {
  String get label => switch (this) {
    UserLoanStatus.menunggu => 'Menunggu Persetujuan',
    UserLoanStatus.antrean => 'Antrean',
    UserLoanStatus.berjalan => 'Disetujui',
    UserLoanStatus.selesai => 'Selesai',
    UserLoanStatus.ditolak => 'Ditolak',
  };

  /// Label pendek untuk badge di kartu.
  String get shortLabel => switch (this) {
    UserLoanStatus.menunggu => 'Menunggu',
    UserLoanStatus.antrean => 'Antrean',
    UserLoanStatus.berjalan => 'Disetujui',
    UserLoanStatus.selesai => 'Selesai',
    UserLoanStatus.ditolak => 'Ditolak',
  };

  /// True kalau status ini berarti perjalanan sudah benar-benar ditutup.
  ///
  /// Dipakai untuk membedakan "Disetujui" dari "Selesai": setelah Admin
  /// menyetujui, statusnya masih [berjalan] sampai user mengisi BBM atau
  /// Daya Listrik.
  bool get perjalananDitutup => this == UserLoanStatus.selesai;
}

/// Data perjalanan nyata dari `dt_perjalanan`.
///
/// Semua field boleh kosong karena baris perjalanan baru dibuat saat
/// pengguna mengisi BBM atau Daya Listrik, bukan saat pengajuan disetujui.
class UserTrip {
  const UserTrip({
    this.id,
    this.kmAwal,
    this.kmAkhir,
    this.tanggalBerangkat = '-',
    this.jamBerangkat = '-',
    this.tanggalKembali = '-',
    this.jamKembali = '-',
    this.status,
    this.keterangan,
  });

  /// Kosong kalau perjalanan belum pernah dicatat.
  static const UserTrip kosong = UserTrip();

  final String? id;
  final double? kmAwal;
  final double? kmAkhir;
  final String tanggalBerangkat;
  final String jamBerangkat;
  final String tanggalKembali;
  final String jamKembali;
  final String? status;
  final String? keterangan;

  bool get ada => id != null && id!.isNotEmpty;

  bool get sudahKembali => tanggalKembali != '-';

  /// True kalau perjalanan sedang berjalan di server.
  ///
  /// Sumbernya `dt_perjalanan.status` yang nilainya `BERANGKAT`. Status ini
  /// diisi Driver lewat aplikasi Driver, jadi User langsung melihat
  /// perjalanannya berjalan tanpa harus menekan tombol apa pun.
  ///
  /// Baris perjalanan yang sudah `SELESAI` tidak dihitung sebagai sedang
  /// berjalan.
  bool get sedangBerjalan {
    final String kode = (status ?? '').trim().toUpperCase();
    if (kode.isEmpty) {
      return false;
    }
    return kode == 'BERANGKAT' || kode == 'BERJALAN' || kode == 'RUNNING';
  }

  /// Jarak tempuh dari km awal ke km akhir; null kalau belum lengkap.
  double? get jarakKm {
    final awal = kmAwal;
    final akhir = kmAkhir;

    if (awal == null || akhir == null) {
      return null;
    }

    final selisih = akhir - awal;
    return selisih > 0 ? selisih : null;
  }

  /// Jarak dalam bentuk teks siap tampil, mis. "45 km".
  String get jarakLabel {
    final nilai = jarakKm;
    return nilai == null ? '-' : '${_bulat(nilai)} Km';
  }

  static int _bulat(double nilai) =>
      nilai == nilai.roundToDouble() ? nilai.round() : nilai.round();
}

/// Satu peminjaman kendaraan milik user, dibaca dari `dt_peminjaman`.
///
/// Dipakai halaman Antrean Saya dan halaman Detail Perjalanan.
class UserLoan {
  const UserLoan({
    required this.kdPeminjaman,
    required this.vehicle,
    required this.borrowerName,
    required this.borrowerPhone,
    required this.startDate,
    required this.startTime,
    required this.returnDate,
    required this.returnTime,
    required this.destination,
    required this.status,
    this.kdUser,
    this.kdDriver,
    this.driverName,
    this.driverPhone,
    this.purpose,
    this.passengerCount,
    this.statusPengisian = StatusPengisian.tidakAda,
    this.trip = UserTrip.kosong,
    this.lokasiJemput,
    this.jarakKm,
    this.catatan,
  });

  /// Nomor peminjaman, mis. `PJM202610060001`.
  final String kdPeminjaman;

  /// Kode peminjam dari `dt_peminjaman.kd_user`.
  final String? kdUser;

  final Vehicle vehicle;
  final String borrowerName;
  final String borrowerPhone;

  /// Tanggal dan waktu pinjam, mis. "21 Sep 2026" dan "09:24".
  final String startDate;
  final String startTime;

  final String returnDate;
  final String returnTime;

  final String destination;
  final UserLoanStatus status;

  final String? kdDriver;
  final String? driverName;
  final String? driverPhone;
  final String? purpose;
  final int? passengerCount;
  /// Lokasi jemput dari dt_peminjaman.
  final String? lokasiJemput;
  /// Perkiraan jarak rute (km) dari penjemputan ke tujuan.
  final double? jarakKm;

  /// Status pengisian BBM/listrik untuk peminjaman tanpa driver (motor).
  final StatusPengisian statusPengisian;

  /// Data perjalanan; [UserTrip.kosong] kalau belum ada.
  final UserTrip trip;

  /// Catatan atau alasan penolakan dari Admin (`dt_peminjaman.catatan`).
  final String? catatan;

  String get catatanLabel => (catatan ?? '').trim();

  bool get punyaCatatan => catatanLabel.isNotEmpty;

  bool get isMobil => vehicle.type == VehicleType.mobil;

  /// True kalau peminjaman ini belum selesai, jadi kendaraan belum kembali.
  bool get aktif =>
      status == UserLoanStatus.berjalan ||
      status == UserLoanStatus.antrean ||
      status == UserLoanStatus.menunggu;

  /// True kalau user sudah memakai kendaraan dan boleh menutup perjalanan.
  bool get sedangBerjalan => status == UserLoanStatus.berjalan;

  bool get punyaDriver => (driverName ?? '').isNotEmpty;

  /// Peminjaman tanpa driver (motor) yang dijalankan user sendiri.
  bool get tanpaDriver => !punyaDriver;

  /// True kalau perjalanan ini benar-benar dijalankan user sendiri:
  /// kendaraan **motor** yang tidak ditugaskan ke driver mana pun, sehingga
  /// user yang menekan "Mulai Perjalanan" dan menutup perjalanan.
  ///
  /// Peminjaman mobil selalu berdriver (bahkan kalau nama driver kebetulan
  /// belum terbaca), jadi tidak pernah masuk kategori ini. Kondisi ini yang
  /// menentukan tombol mulai dan alur penutupan di sisi User; untuk peta
  /// pelacakan, syaratnya berbeda (cukup ada driver pengirim GPS).
  /// True kalau kendaraan bertipe motor.
  bool get isMotor => vehicle.type == VehicleType.motor || !isMobil;

  bool get dijalankanUserSendiri => !isMobil;

  /// True kalau ada pengisian yang masih menunggu persetujuan Admin, jadi
  /// "Mulai Perjalanan" belum boleh ditekan (motor).
  bool get pengisianMenunggu => statusPengisian == StatusPengisian.menunggu;

  /// True kalau pengisian sudah disetujui atau selesai.
  bool get pengisianDisetujui =>
      statusPengisian == StatusPengisian.disetujui ||
      statusPengisian == StatusPengisian.selesai;

  /// Gerbang "Mulai Perjalanan" untuk motor: diizinkan kalau pengisian sudah
  /// disetujui ATAU tidak ada pengisian (di-skip); hanya diblokir saat masih
  /// menunggu persetujuan Admin.
  ///
  /// Peminjaman berdriver tidak memakai tombol ini (Driver yang mulai), jadi
  /// nilainya tidak relevan di sana.
  bool get bolehMulaiPerjalanan => tanpaDriver && !pengisianMenunggu;

  /// Alasan "Mulai Perjalanan" dinonaktifkan; null kalau diizinkan.
  String? get alasanMulaiDitahan {
    if (pengisianMenunggu) {
      return 'Pengisian BBM/listrik masih menunggu persetujuan Admin.';
    }
    return null;
  }

  /// Tanggal + waktu pinjam untuk kartu antrean.
  String get jadwalMulai => '$startDate, $startTime';

  /// Tanggal + waktu kembali untuk kartu antrean.
  String get jadwalKembali => '$returnDate, $returnTime';

  String get tujuanLabel => destination.isEmpty ? '-' : destination;

  String get keperluanLabel =>
      (purpose ?? '').trim().isEmpty ? '-' : purpose!.trim();

  String get penumpangLabel =>
      passengerCount == null ? '-' : '$passengerCount Orang';

  String get driverLabel => punyaDriver ? driverName! : '-';

  String get driverPhoneLabel {
    final phone = (driverPhone ?? '').trim();
    return (phone.isEmpty || phone == '-') ? '-' : phone;
  }

  bool get punyaDriverPhone =>
      (driverPhone ?? '').trim().isNotEmpty && (driverPhone ?? '').trim() != '-';
}
