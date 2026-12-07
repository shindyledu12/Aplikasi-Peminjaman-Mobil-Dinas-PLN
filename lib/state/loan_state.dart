import 'package:flutter/material.dart';
import 'dart:async';
import '../data/vehicle_data.dart';
import '../models/history_models.dart';
import '../models/user_loan.dart';
import '../models/vehicle.dart';
import '../services/api_client.dart';
import '../services/api_dashboard_service.dart';
import '../services/api_history_service.dart';
import '../services/api_loan_request_service.dart';
import '../services/api_trip_completion_service.dart';
import '../services/api_user_loan_service.dart';
import '../services/trip_session_store.dart';

enum LoanStatus { pengajuan, antrean, disetujui, dalamPerjalanan, selesai }

extension LoanStatusLabel on LoanStatus {
  String get label => switch (this) {
    LoanStatus.pengajuan => 'Pengajuan',
    LoanStatus.antrean => 'Antrean',
    LoanStatus.disetujui => 'Disetujui',
    LoanStatus.dalamPerjalanan => 'Dalam Perjalanan',
    LoanStatus.selesai => 'Selesai',
  };
}

class Driver {
  const Driver({required this.name, required this.phone});

  final String name;
  final String phone;
}

class LoanDraft {
  const LoanDraft({
    required this.borrowDate,
    required this.borrowTime,
    required this.returnDate,
    required this.returnTime,
    required this.destination,
    required this.passengerCount,
    required this.purpose,
  });

  const LoanDraft.empty()
      : borrowDate = '',
        borrowTime = '',
        returnDate = '',
        returnTime = '',
        destination = '',
        passengerCount = '',
        purpose = '';

  final String borrowDate;
  final String borrowTime;
  final String returnDate;
  final String returnTime;
  final String destination;
  final String passengerCount;
  final String purpose;
}

class LoanState extends ChangeNotifier {
  LoanState({DashboardSummary? summary})
    : _summary = summary ?? const DashboardSummary.empty(),
      currentVehicle = dummyVehicles.first,
      // Nilai awal harus berarti "tidak ada peminjaman aktif", bukan
      // "sedang perjalanan". Kalau awalnya `dalamPerjalanan`, kartu
      // "Perjalanan Aktif" di Beranda sudah berisi 1 padahal database belum
      // punya perjalanan apa pun.
      status = LoanStatus.selesai;

  Vehicle currentVehicle;
  Vehicle? selectedVehicle;
  LoanStatus status;
  LoanDraft? draft;

  /// Peminjaman yang sedang berjalan, dibaca dari `dt_peminjaman`.
  ///
  /// Sumber ini yang dipakai halaman Antrean Saya dan Detail Perjalanan.
  /// Null berarti tidak ada peminjaman aktif milik user ini.
  UserLoan? activeLoan;

  /// True selama peminjaman aktif dimuat dari server.
  bool isLoadingLoan = false;

  /// Pesan error terakhir saat peminjaman gagal dimuat.
  String? loanError;

  /// Catatan perjalanan yang dibuat aplikasi: waktu "Mulai Perjalanan" dan
  /// kilometer awal yang jadi dasar hitung jarak tempuh.
  ///
  /// Satu instance per [LoanState], jadi status "dalam perjalanan" ikut
  /// hilang kalau state diganti (mis. pada widget test).
  final TripSessionStore catatanPerjalanan = TripSessionStore();

  /// Membaca catatan perjalanan dari penyimpanan, lalu memperbarui tampilan.
  ///
  /// Hanya sekali jalan; dipanggil halaman yang perlu tahu apakah
  /// perjalanan sudah dimulai.
  Future<void> muatCatatan() async {
    final bool sebelumnya = catatanPerjalanan.sudahDimuat;
    await catatanPerjalanan.muat();
    if (!sebelumnya) {
      _notify();
    }
  }

  /// Menandai perjalanan mulai: waktu berangkat dan kilometer awal dicatat,
  /// lalu langkah "Dalam Perjalanan" di progress bar ikut menyala.
  ///
  /// Mengembalikan pesan error, atau `null` kalau berhasil.
  Future<String?> mulaiPerjalanan(UserLoan loan) async {
    if (!loan.sedangBerjalan) {
      return 'Peminjaman ini belum disetujui Admin.';
    }

    if (catatanPerjalanan.sedangJalan(loan.kdPeminjaman)) {
      return null;
    }

    // Kilometer awal diambil dari database; ringkasan dimuat dulu kalau
    // belum ada supaya angkanya bukan nol karena kebetulan.
    if (!_summaryDimuat) {
      try {
        await loadSummary(kdUser: _kdUserTersimpan ?? '')
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }

    await catatanPerjalanan.mulai(
      kdPeminjaman: loan.kdPeminjaman,
      kmAwal: odometerAwal(loan),
    );

    activeLoan = loan;
    status = LoanStatus.dalamPerjalanan;
    _notify();
    return null;
  }

  /// Kilometer awal untuk perjalanan yang baru dimulai.
  ///
  /// Diambil dari odometer terakhir yang tercatat di database: kolom
  /// `km_awal` pada peminjaman ini lebih dulu, lalu kilometer terakhir di
  /// ringkasan Beranda. Kalau keduanya belum ada, angkanya 0.
  double odometerAwal(UserLoan loan) {
    final double? dariPeminjaman = loan.trip.kmAwal;
    if (dariPeminjaman != null && dariPeminjaman > 0) {
      return dariPeminjaman;
    }

    final LastTrip? terakhir = _summary.perjalananTerakhir;
    if (terakhir != null) {
      if (terakhir.kmAkhir != null && terakhir.kmAkhir! > 0) {
        return terakhir.kmAkhir!;
      }
      if (terakhir.kmAwal != null && terakhir.kmAwal! > 0) {
        return terakhir.kmAwal!;
      }
    }

    return dariPeminjaman ?? 0;
  }

  /// Menyiapkan catatan perjalanan untuk halaman penyelesaian, supaya
  /// kilometer tetap punya sumber walaupun tombol "Mulai Perjalanan"
  /// belum pernah ditekan.
  Future<void> siapkanCatatan(UserLoan loan) async {
    if (catatanPerjalanan.ambil(loan.kdPeminjaman) != null) {
      return;
    }

    if (!_summaryDimuat) {
      await loadSummary(kdUser: _kdUserTersimpan ?? '');
    }

    await catatanPerjalanan.siapkan(
      kdPeminjaman: loan.kdPeminjaman,
      kmAwal: odometerAwal(loan),
    );
    _notify();
  }

  /// Membekukan kilometer akhir saat perjalanan ditutup.
  Future<void> tutupPerjalanan({
    required String kdPeminjaman,
    required double kmAkhir,
  }) => catatanPerjalanan.tutup(kdPeminjaman: kdPeminjaman, kmAkhir: kmAkhir);

  /// Driver yang ditetapkan pada [activeLoan]; null kalau motor atau
  /// belum ada driver.
  Driver? get driver {
    final loan = activeLoan;
    if (loan == null || !loan.punyaDriver) {
      return null;
    }

    return Driver(name: loan.driverName!, phone: loan.driverPhone ?? '');
  }

  /// Memuat ulang semua data user setelah perjalanan ditutup.
  ///
  /// Setelah transaksi BBM atau listrik tersimpan, server sudah mengembalikan
  /// kendaraan ke status Tersedia. Memuat ulang ringkasan dan peminjaman aktif
  /// membuat angka "Kendaraan Tersedia" di Beranda serta isi Antrean Saya
  /// langsung ikut berubah tanpa perlu menutup aplikasi.
  Future<void> refreshAfterTrip({String kdUser = ''}) async {
    final String user = kdUser.isNotEmpty ? kdUser : (_kdUserTersimpan ?? '');
    await loadSummary(kdUser: user);
    await loadHistoryCount(kdUser: user);
    await loadActiveLoan(kdUser: user);
  }

  /// Memuat peminjaman aktif milik user dari server.
  ///
  /// [kdUser] boleh kosong kalau peminjaman tidak perlu difilter user.
  /// Mengembalikan pesan error, atau `null` kalau berhasil.
  Future<String?> loadActiveLoan({
    String kdUser = '',
    UserLoanService? service,
  }) async {
    final String user = kdUser.isNotEmpty ? kdUser : (_kdUserTersimpan ?? '');
    if (user.isEmpty && service == null && ApiUserLoanService.testFactory == null) {
      activeLoan = null;
      status = LoanStatus.selesai;
      isLoadingLoan = false;
      notifyListeners();
      return null;
    }

    isLoadingLoan = true;
    loanError = null;
    notifyListeners();

    final UserLoanService aktif =
        service ?? ApiUserLoanService.create(user);

    _kdUserTersimpan = user;

    // Catatan "Mulai Perjalanan" dibaca lebih dulu supaya langkah progress
    // bar sudah benar sejak kartu pertama kali tampil.
    await catatanPerjalanan.muat();

    final DataResult<UserLoan?> result = await aktif.loadActiveLoan();

    isLoadingLoan = false;

    if (result.isError) {
      loanError = result.errorMessage ?? 'Gagal memuat peminjaman.';
      notifyListeners();
      return loanError!;
    }

    _terapkanPeminjaman(result.data);
    notifyListeners();
    return null;
  }

  /// Menyalin data peminjaman server ke field yang dipakai halaman.
  ///
  /// Setelah perjalanan selesai, server tidak punya peminjaman aktif lagi,
  /// jadi [activeLoan] ikut dikosongkan.
  void _terapkanPeminjaman(UserLoan? loan) {
    activeLoan = loan;

    if (loan == null) {
      status = LoanStatus.selesai;
      return;
    }

    currentVehicle = loan.vehicle;
    status = switch (loan.status) {
      UserLoanStatus.menunggu => LoanStatus.pengajuan,
      UserLoanStatus.antrean => LoanStatus.antrean,
      // Admin sudah menyetujui, tapi perjalanan belum ditutup. Statusnya
      // "Disetujui" sampai Driver memulai perjalanan; setelah itu langkahnya
      // naik ke "Dalam Perjalanan". "Selesai" baru muncul setelah perjalanan
      // ditutup Driver.
      //
      // Status "Dalam Perjalanan" dibaca dari server
      // (`dt_perjalanan.status = BERANGKAT`), jadi User langsung melihat
      // perjalanannya berjalan begitu Driver memulainya. Catatan lokal
      // tetap dipakai sebagai cadangan untuk data yang sudah tercatat
      // sebelum fitur Driver ada.
      UserLoanStatus.berjalan =>
        loan.trip.sedangBerjalan ||
                catatanPerjalanan.sedangJalan(loan.kdPeminjaman)
            ? LoanStatus.dalamPerjalanan
            : LoanStatus.disetujui,
      UserLoanStatus.selesai => LoanStatus.selesai,
      UserLoanStatus.ditolak => LoanStatus.selesai,
    };

    draft = LoanDraft(
      borrowDate: loan.startDate,
      borrowTime: loan.startTime,
      returnDate: loan.returnDate,
      returnTime: loan.returnTime,
      destination: loan.tujuanLabel,
      passengerCount: '${loan.passengerCount ?? ''}',
      purpose: loan.keperluanLabel,
    );
  }

  /// Mengganti peminjaman aktif tanpa server; dipakai widget test.
  set activeLoanForTest(UserLoan? loan) => _terapkanPeminjaman(loan);

  /// Memuat satu peminjaman tertentu dari server.
  ///
  /// Dipakai halaman Antrean Saya saat dibuka dari baris "Aktivitas
  /// Terakhir", supaya yang tampil adalah alur peminjaman yang dipilih.
  /// Mengembalikan pesan error, atau `null` kalau berhasil.
  Future<String?> loadLoan({
    required String kdPeminjaman,
    UserLoanService? service,
  }) async {
    if (kdPeminjaman.isEmpty) {
      return 'Nomor peminjaman tidak boleh kosong.';
    }

    isLoadingLoan = true;
    loanError = null;
    notifyListeners();

    final UserLoanService aktif =
        service ?? ApiUserLoanService.create(_kdUserTersimpan);

    await catatanPerjalanan.muat();

    final DataResult<List<UserLoan>> result = await aktif.loadLoans(
      kdPeminjaman: kdPeminjaman,
    );

    isLoadingLoan = false;

    if (result.isError) {
      loanError = result.errorMessage ?? 'Gagal memuat peminjaman.';
      notifyListeners();
      return loanError!;
    }

    final List<UserLoan> loans = result.data ?? const <UserLoan>[];
    _terapkanPeminjaman(loans.isEmpty ? null : loans.first);
    notifyListeners();
    return null;
  }

  /// Kode user terakhir yang dipakai untuk memuat peminjaman.
  String? get kdUserTersimpan => _kdUserTersimpan;
  String? _kdUserTersimpan;

  /// Mereset seluruh data lokal peminjaman dan ringkasan saat user logout / berganti akun.
  void reset() {
    activeLoan = null;
    status = LoanStatus.selesai;
    draft = const LoanDraft.empty();
    _summary = const DashboardSummary.empty();
    _summaryDimuat = false;
    _summaryError = null;
    _historyCountDatabase = 0;
    _kdUserTersimpan = null;
    loanError = null;
    isLoadingLoan = false;
    unawaited(catatanPerjalanan.reset());
    _notify();
  }

  DashboardSummary _summary;
  bool _isLoadingSummary = false;
  bool _summaryDimuat = false;
  String? _summaryError;

  /// Ringkasan angka Beranda; diambil dari `dashboard.php`.
  DashboardSummary get summary => _summary;

  bool get isLoadingSummary => _isLoadingSummary;

  /// Pesan error terakhir saat ringkasan gagal dimuat, kalau ada.
  String? get summaryError => _summaryError;

  /// Jumlah pengajuan yang sedang diproses.
  ///
  /// Menghitung pengajuan yang belum disetujui (`P`) dan yang sudah
  /// disetujui (`D`) sekaligus. Kartu "Pengajuan Aktif" sengaja memakai
  /// [pendingApprovals] supaya tidak beririsan dengan "Perjalanan Aktif".
  int get activeSubmissions => _summary.pengajuanAktif;

  /// Jumlah pengajuan yang masih berjalan di tahap pengajuan, yaitu yang
  /// statusnya `P` (menunggu keputusan atasan).
  ///
  /// Angkanya berasal dari `pengajuan.menunggu_persetujuan` di
  /// `dashboard.php`, jadi sama dengan isi kolom status `P` di
  /// `dt_peminjaman`. Dipakai kartu "Pengajuan Aktif" di Beranda dan
  /// sekaligus jadi isi halaman Pengajuan Aktif, sehingga angka di kartu
  /// selalu sama dengan jumlah baris di halamannya.
  ///
  /// Pengajuan yang sudah disetujui (`D`) tidak dihitung di sini: sejak saat
  /// itu ia bukan lagi pengajuan, melainkan peminjaman yang ditangani di
  /// "Perjalanan Aktif".
  int get pendingApprovals => _summary.menungguPersetujuan;

  /// Jumlah peminjaman yang sudah disetujui atasan dan belum selesai
  /// (status `D`), yaitu tahap "Perjalanan Aktif".
  ///
  /// Status `D` berarti disetujui, tapi belum tentu sedang bepergian:
  /// perjalanan baru berjalan setelah pengguna menekan "Mulai Perjalanan".
  int get approvedTrips =>
      _summaryDimuat ? _summary.pengajuanDisetujui : (hasActiveTrip ? 1 : 0);

  /// True kalau ada perjalanan yang benar-benar sedang berlangsung.
  ///
  /// "Perjalanan aktif" bukan berarti "punya pengajuan". Pengajuan yang
  /// baru dikirim (status `P`, menunggu persetujuan) maupun yang sudah
  /// disetujui tapi belum dimulai bepergian (status `D`) TIDAK dihitung
  /// di sini — keduanya masih punya tahap sendiri di Antrean Saya.
  ///
  /// Penandanya adalah [status] lokal, bukan angka
  /// `perjalanan.sedang_berjalan` dari `dashboard.php`. Alasannya: server belum
  /// punya tindakan "mulai perjalanan", sehingga baris `dt_perjalanan` baru
  /// dibuat saat perjalanan ditutup (isi BBM/Daya Listrik) dan selalu
  /// berstatus SELESAI. Angka itu praktis tidak pernah menandai perjalanan
  /// yang sedang jalan.
  ///
  /// [status] di sini diset oleh pasangan yang sama dengan halaman Antrean
  /// Saya: [mulaiPerjalanan] saat pengguna menekan "Mulai Perjalanan", dan
  /// [completeTrip] saat perjalanan ditutup. Karena keduanya memakai satu
  /// sumber, angka di Beranda tidak mungkin berbeda dengan badge status di
  /// Antrean Saya.
  bool get hasActiveTrip {
    // Tahap 3: perjalanan dimulai dan belum ditutup.
    if (status == LoanStatus.dalamPerjalanan) {
      return true;
    }

    // Pengajuan yang masih diproses: menunggu persetujuan (`P`), antrean
    // (`A`), atau sudah disetujui (`D`). Semuanya belum bepergian, berapa pun
    // angka di ringkasan.
    if (status != LoanStatus.selesai) {
      return false;
    }

    // Tahap 4, atau belum ada peminjaman aktif sama sekali: andalkan angka
    // server kalau someday benar-benar melaporkan perjalanan yang sedang jalan.
    return _summaryDimuat && _summary.sedangBerjalan > 0;
  }

  /// Memuat ulang ringkasan dan jumlah riwayat dari server.
  ///
  /// Dipakai Beranda setiap kali halaman itu terlihat kembali, sehingga angka
  /// "Menunggu Persetujuan" dan "Riwayat" ikut berubah setelah pengajuan baru
  /// dikirim atau setelah Admin menyetujui lewat aplikasi admin — tanpa
  /// harus menutup aplikasi.
  Future<void> refreshRingkasan({String kdUser = ''}) async {
    final String user = kdUser.isNotEmpty ? kdUser : (_kdUserTersimpan ?? '');
    await loadSummary(kdUser: user);
    await loadHistoryCount(kdUser: user);
  }

  /// Jumlah riwayat yang benar-benar tercatat di database.
  ///
  /// Diisi oleh [loadHistoryCount] dari `riwayat.php`, yaitu sumber yang sama
  /// dengan halaman Riwayat Kendaraan.
  int? _historyCountDatabase;

  /// Jumlah perjalanan yang sudah tercatat di riwayat.
  ///
  /// Angka diambil dari `riwayat.php` supaya kotak "Riwayat" di Beranda selalu
  /// sama dengan isi database. Selama belum terhitung, atau request-nya gagal,
  /// memakai angka ringkasan dashboard supaya kartu tetap terisi.
  int get historyCount => _historyCountDatabase ?? _summary.riwayatPerjalanan;

  /// Menghitung ulang jumlah riwayat dari database.
  ///
  /// Memakai [HistoryService] yang sama dengan halaman Riwayat, jadi angka di
  /// Beranda dan daftar riwayat tidak mungkin berbeda sumber.
  Future<void> loadHistoryCount({String? kdUser, HistoryService? service}) async {
    final String user = (kdUser != null && kdUser.isNotEmpty)
        ? kdUser
        : (_kdUserTersimpan ?? '');
    if (user.isEmpty && service == null && ApiHistoryService.testFactory == null) {
      _historyCountDatabase = 0;
      _notify();
      return;
    }
    final HistoryService aktif =
        service ?? ApiHistoryService.create(null, user);

    final DataResult<List<TripHistory>> hasil = await aktif.loadTrips();

    // Gagal memuat: angka lama dipertahankan, bukan di-reset ke nol.
    if (hasil.isError || _disposed) {
      return;
    }

    // Hasil kosong berarti tabel riwayat memang belum punya baris.
    _historyCountDatabase = hasil.data?.length ?? 0;
    _notify();
  }

  /// Jumlah kendaraan per status, untuk kartu ringkasan di Beranda.
  int vehicleCountFor(VehicleStatus status) => switch (status) {
    VehicleStatus.tersedia => _summary.kendaraanTersedia,
    VehicleStatus.digunakan => _summary.kendaraanDigunakan,
    VehicleStatus.perawatan => _summary.kendaraanPerawatan,
  };

  /// Jumlah kendaraan untuk satu jenis dan status.
  ///
  /// [jenis]Kosong berarti semua jenis, jadi angkanya sama dengan
  /// [vehicleCountFor].
  int vehicleCountBy({VehicleType? jenis, required VehicleStatus status}) {
    if (jenis == null) {
      return vehicleCountFor(status);
    }

    final VehicleBreakdown angka = jenis == VehicleType.mobil
        ? _summary.mobil
        : _summary.motor;

    return switch (status) {
      VehicleStatus.tersedia => angka.tersedia,
      VehicleStatus.digunakan => angka.digunakan,
      VehicleStatus.perawatan => angka.perawatan,
    };
  }

  /// Mengambil ulang ringkasan dari server.
  ///
  /// [kdUser] boleh kosong kalau peminjaman tidak perlu difilter user;
  /// kalau kosong, kode user terakhir yang dipakai ikut lagi. Tanpa begitu,
  /// panggilan tanpa `kdUser` akan menghitung pengajuan SEMUA user dan
  /// angka kartu Beranda jadi tidak sesuai dengan miliknya sendiri.
  ///
  /// Mengembalikan pesan error bila gagal, atau `null` kalau berhasil.
  Future<String?> loadSummary({
    String kdUser = '',
    DashboardService? service,
  }) async {
    final String user = kdUser.isNotEmpty ? kdUser : (_kdUserTersimpan ?? '');
    if (user.isEmpty && service == null && ApiDashboardService.testFactory == null) {
      _summary = const DashboardSummary.empty();
      _summaryDimuat = true;
      _isLoadingSummary = false;
      _notify();
      return null;
    }
    if (user.isNotEmpty && user != _kdUserTersimpan) {
      _historyCountDatabase = null;
    }
    _kdUserTersimpan = user;

    _isLoadingSummary = true;
    _summaryError = null;
    _notify();

    final DashboardService aktif =
        service ?? ApiDashboardService.create(user);

    final result = await aktif.load();

    _isLoadingSummary = false;

    if (result.isError || result.data == null) {
      _summaryError = result.errorMessage;
      _notify();
      return _summaryError ?? 'Gagal memuat ringkasan.';
    }

    _summary = result.data!;
    _summaryDimuat = true;
    _notify();
    return null;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Notifikasi yang aman dipanggil dari callback async.
  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void beginNewRequest() {
    selectedVehicle = null;
    notifyListeners();
  }

  void clearSelectedVehicle() {
    selectedVehicle = null;
    notifyListeners();
  }

  void selectVehicle(Vehicle vehicle) {
    if (vehicle.status != VehicleStatus.tersedia) {
      return;
    }

    selectedVehicle = vehicle;
    notifyListeners();
  }

  /// Nomor peminjaman dari server setelah pengajuan berhasil.
  String? submittedNumber;

  bool _isSubmitting = false;

  /// True selama pengajuan sedang dikirim ke server.
  bool get isSubmitting => _isSubmitting;

  Future<String?> submit({
    required Vehicle vehicle,
    required String borrowDate,
    required String borrowTime,
    required String returnDate,
    required String returnTime,
    required String destination,
    required String passengerCount,
    required String purpose,
    DateTime? borrowDateValue,
    DateTime? returnDateValue,
    TimeOfDay? borrowTimeValue,
    TimeOfDay? returnTimeValue,
    String kdUser = '',
    LoanRequestService? service,
  }) async {
    if (vehicle.status != VehicleStatus.tersedia) {
      return 'Kendaraan sedang dipakai atau dalam perawatan.';
    }

    _isSubmitting = true;
    notifyListeners();

    final LoanRequestService aktif =
        service ?? ApiLoanRequestService.create(kdUser.isEmpty ? null : kdUser);

    final result = await aktif.submitLoan(
      kdUser: kdUser,
      kdKendaraan: vehicle.code,
      // Kalau tanggal/waktu asli tidak tersedia (mis. diisi otomatis),
      // format teks yang sudah tampil dipakai sebagai sumber.
      tanggalMulai: borrowDateValue ?? _teksKeTanggal(borrowDate),
      tanggalSelesai: returnDateValue ?? _teksKeTanggal(returnDate),
      jamMulai: borrowTimeValue ?? _teksKeJam(borrowTime),
      jamSelesai: returnTimeValue ?? _teksKeJam(returnTime),
      tujuan: destination,
      keperluan: purpose,
      jumlahPenumpang: int.tryParse(passengerCount.trim()),
    );

    _isSubmitting = false;

    if (result.isError || result.data == null) {
      notifyListeners();
      return result.errorMessage ?? 'Pengajuan gagal dikirim.';
    }

    selectedVehicle = vehicle;
    currentVehicle = vehicle;
    status = LoanStatus.pengajuan;
    submittedNumber = result.data;
    draft = LoanDraft(
      borrowDate: borrowDate,
      borrowTime: borrowTime,
      returnDate: returnDate,
      returnTime: returnTime,
      destination: destination,
      passengerCount: passengerCount,
      purpose: purpose,
    );
    notifyListeners();
    return null;
  }

  /// Mengubah teks tanggal "21 Sep 2026" menjadi [DateTime].
  ///
  /// Dipakai kalau tanggal asli dari date picker tidak tersedia.
  static DateTime _teksKeTanggal(String teks) {
    const bulan = [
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

    final bagian = teks.trim().split(RegExp(r'\s+'));
    if (bagian.length == 3) {
      final hari = int.tryParse(bagian[0]);
      final indexBulan = bulan.indexWhere(
        (b) => b.toLowerCase() == bagian[1].toLowerCase(),
      );
      final tahun = int.tryParse(bagian[2]);
      if (hari != null && indexBulan != -1 && tahun != null) {
        return DateTime(tahun, indexBulan + 1, hari);
      }
    }

    return DateTime.now();
  }

  /// Mengubah teks jam "09.00" menjadi [TimeOfDay].
  static TimeOfDay _teksKeJam(String teks) {
    final bagian = teks.trim().split(RegExp(r'[.:]'));
    if (bagian.length >= 2) {
      final jam = int.tryParse(bagian[0]);
      final menit = int.tryParse(bagian[1]);
      if (jam != null && menit != null) {
        return TimeOfDay(hour: jam, minute: menit);
      }
    }

    return const TimeOfDay(hour: 9, minute: 0);
  }

  void setStatus(LoanStatus nextStatus) {
    status = nextStatus;
    notifyListeners();
  }

  void completeTrip() {
    status = LoanStatus.selesai;
    notifyListeners();
  }

  /// Menandai perjalanan selesai di server.
  ///
  /// Dipakai kendaraan listrik yang tidak punya transaksi pengisian, jadi
  /// hanya perlu menutup perjalanan dan mengembalikan kendaraan ke pool.
  /// Mengembalikan pesan error, atau `null` kalau berhasil.
  Future<String?> completeTripRemote({
    required String kdKendaraan,
    int? kmAkhir,
  }) async {
    if (kdKendaraan.isEmpty) {
      return 'Kode kendaraan tidak boleh kosong.';
    }

    try {
      final DataResult<String> hasil = await _tripService()
          .selesaikanPerjalanan(
            kdKendaraan: kdKendaraan,
            kdPeminjaman: submittedNumber,
            kmAkhir: kmAkhir,
          );

      if (hasil.isError) {
        return hasil.errorMessage;
      }

      await loadSummary(kdUser: _kdUserTersimpan ?? '');
      await loadHistoryCount(kdUser: _kdUserTersimpan);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Service penyelesaian perjalanan, bisa diganti lewat tripService.
  TripCompletionService _tripService() =>
      _tripServiceOverride ?? ApiTripCompletionService.create();

  TripCompletionService? _tripServiceOverride;

  /// Mengganti service penyelesaian perjalanan; dipakai widget test.
  set tripService(TripCompletionService service) =>
      _tripServiceOverride = service;
}

class LoanStateScope extends InheritedNotifier<LoanState> {
  const LoanStateScope({
    super.key,
    required LoanState state,
    required super.child,
  }) : super(notifier: state);

  static LoanState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LoanStateScope>();
    assert(scope != null, 'LoanStateScope tidak ditemukan pada context.');
    return scope!.notifier!;
  }

  /// Versi [of] yang tidak error kalau state belum ada; dipakai halaman
  /// yang bisa dibuka tanpa pembungkus, misalnya dari deep link notifikasi.
  static LoanState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LoanStateScope>()?.notifier;
}
