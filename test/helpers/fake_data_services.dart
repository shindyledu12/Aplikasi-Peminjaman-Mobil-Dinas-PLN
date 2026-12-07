import 'package:flutter_application_plnmobile/data/admin_dashboard_data.dart';
import 'package:flutter_application_plnmobile/data/admin_notification_data.dart';
import 'package:flutter_application_plnmobile/data/admin_vehicle_data.dart';
import 'package:flutter_application_plnmobile/data/driver_data.dart';
import 'package:flutter_application_plnmobile/data/history_data.dart';
import 'package:flutter_application_plnmobile/data/loan_request_data.dart';
import 'package:flutter_application_plnmobile/data/recent_activity_data.dart';
import 'package:flutter_application_plnmobile/models/recent_activity.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/data/vehicle_loan_data.dart';
import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/models/admin_notification.dart';
import 'package:flutter_application_plnmobile/models/driver.dart';
import 'package:flutter_application_plnmobile/models/vehicle_loan.dart';
import 'package:flutter_application_plnmobile/services/api_admin_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_admin_dashboard_service.dart';
import 'package:flutter_application_plnmobile/services/api_admin_notification_service.dart';
import 'package:flutter_application_plnmobile/services/api_dashboard_service.dart';
import 'package:flutter_application_plnmobile/services/api_driver_service.dart';
import 'package:flutter_application_plnmobile/services/api_driver_task_service.dart';
import 'package:flutter_application_plnmobile/services/api_fueling_request_service.dart';
import 'package:flutter_application_plnmobile/services/api_energy_transaction_service.dart';
import 'package:flutter_application_plnmobile/services/api_fuel_service.dart';
import 'package:flutter_application_plnmobile/services/api_loan_request_service.dart';
import 'package:flutter_application_plnmobile/services/api_profile_service.dart';
import 'package:flutter_application_plnmobile/services/api_recent_activity_service.dart';
import 'package:flutter_application_plnmobile/services/api_reference_service.dart';
import 'package:flutter_application_plnmobile/services/api_user_loan_service.dart';
import 'package:flutter_application_plnmobile/services/api_trip_completion_service.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/services/api_history_service.dart';
import 'package:flutter_application_plnmobile/services/api_notification_service.dart';
import 'package:flutter_application_plnmobile/services/api_vehicle_service.dart';

import 'fake_driver_data.dart';

/// Memastikan halaman yang datanya diambil dari backend memakai data dummy
/// selama widget test berjalan.
///
/// Flutter test binding membuat setiap request HTTP gagal dengan status 400,
/// jadi tanpa ini semua halaman yang sudah terhubung ke API akan selalu
/// menampilkan error. Di aplikasi nyata fungsi ini tidak pernah dipanggil,
/// sehingga request tetap benar-benar dikirim ke server.
void useFakeDataServices() {
  ApiVehicleService.testFactory = _FakeVehicleService.new;
  ApiVehicleService.adminTestFactory = () => const _FakeAdminVehicleService();
  ApiHistoryService.testFactory = (_) => const DummyHistoryService();
  ApiEnergyTransactionService.testFactory = () =>
      const _FakeEnergyTransactionService();
  ApiNotificationService.testFactory = (_) => const DummyNotificationService();
  ApiAdminLoanService.testFactory = _FakeAdminLoanService.new;
  ApiLoanRequestService.testFactory = (_) => const DummyLoanRequestService();
  ApiDashboardService.testFactory = (_) => const _FakeDashboardService();
  ApiRecentActivityService.testFactory = (_) =>
      const _FakeRecentActivityService();
  ApiProfileService.testFactory = (_) => const _FakeProfileService();
  ApiFuelService.testFactory = () => const _FakeFuelService();
  ApiReferenceService.testFactory = () => const _FakeReferenceService();
  ApiUserLoanService.testFactory = (_) => const _FakeUserLoanService();
  _FakeUserLoanService.loan = _FakeUserLoanService.dummyUserLoan;
  ApiTripCompletionService.testFactory = () => const _FakeTripService();
  ApiDriverService.testFactory = () => const _FakeDriverService();
  ApiDriverTaskService.testFactory = () => const FakeDriverTaskService();
  ApiFuelingRequestService.testFactory = () =>
      const FakeFuelingRequestService();
  ApiAdminNotificationService.testFactory = (_) =>
      const _FakeAdminNotificationService();
  ApiAdminDashboardService.testFactory = () =>
      const _FakeAdminDashboardService();
}

/// Mengembalikan ke perilaku normal (memanggil HTTP sungguhan).
void useRealDataServices() {
  ApiVehicleService.testFactory = null;
  ApiVehicleService.adminTestFactory = null;
  _FakeVehicleService.vehicles = null;
  _FakeAdminVehicleService.vehicles = null;
  ApiHistoryService.testFactory = null;
  ApiEnergyTransactionService.testFactory = null;
  ApiNotificationService.testFactory = null;
  ApiAdminLoanService.testFactory = null;
  ApiLoanRequestService.testFactory = null;
  ApiDashboardService.testFactory = null;
  ApiRecentActivityService.testFactory = null;
  ApiProfileService.testFactory = null;
  ApiFuelService.testFactory = null;
  ApiReferenceService.testFactory = null;
  ApiUserLoanService.testFactory = null;
  _FakeUserLoanService.loan = _FakeUserLoanService.dummyUserLoan;
  ApiTripCompletionService.testFactory = null;
  ApiDriverService.testFactory = null;
  ApiDriverTaskService.testFactory = null;
  ApiFuelingRequestService.testFactory = null;
  ApiAdminNotificationService.testFactory = null;
  ApiAdminDashboardService.testFactory = null;
}

/// Mengganti daftar kendaraan yang dikembalikan fake halaman user.
void fakeVehicles(List<Vehicle> value) => _FakeVehicleService.vehicles = value;

/// Memulihkan daftar kendaraan bawaan pada fake.
void resetFakeVehicles() => _FakeVehicleService.vehicles = null;

/// Mengganti daftar kendaraan yang dikembalikan fake halaman Admin.
///
/// Null berarti memakai [dummyAdminVehicles] lagi.
void fakeAdminVehicles(List<Vehicle>? value) =>
    _FakeAdminVehicleService.vehicles = value;

/// Test bisa mengatur peminjaman yang dikembalikan fake ini.
void fakeUserLoan(UserLoan? value) => _FakeUserLoanService.loan = value;

/// Memulihkan peminjaman bawaan pada fake.
void resetFakeUserLoan() =>
    _FakeUserLoanService.loan = _FakeUserLoanService.dummyUserLoan;

/// Memulihkan peminjaman bawaan pada fake setelah test selesai.

/// Peminjaman bawaan yang dipakai fake.
UserLoan get fakeDefaultUserLoan => _FakeUserLoanService.dummyUserLoan;

/// Peminjaman dengan perjalanan yang sedang berjalan.
///
/// Dipakai test antrean User untuk memeriksa tombol "Detail Perjalanan".
UserLoan fakeBerjalanUserLoan() => _FakeUserLoanService.berjalanUserLoan();

/// Jumlah unggahan foto profil yang dicatat fake (buat pengujian).
int get fakeFotoProfilPanggilan => _FakeProfileService.unggahFotoDipanggil;

/// Isi byte foto profil terakhir yang dikirim fake.
List<int>? get fakeFotoProfilBytes => _FakeProfileService.fotoTerakhir;

/// Nama berkas foto profil terakhir yang dikirim fake.
String? get fakeFotoProfilNamaFile => _FakeProfileService.namaFileFotoTerakhir;

/// URL foto profil yang dikembalikan fake setelah unggahan sukses.
String get fakeFotoProfilUrl => _FakeProfileService.fotoProfilUrl;

/// Mengosongkan catatan unggahan foto profil fake.
void resetFakeFotoProfil() {
  _FakeProfileService.unggahFotoDipanggil = 0;
  _FakeProfileService.fotoTerakhir = null;
  _FakeProfileService.namaFileFotoTerakhir = null;
}

/// Kendaraan versi offline untuk halaman Admin.
///
/// Dipisah dari fake user karena data dummynya berbeda: Admin memakai
/// `dummyAdminVehicles`, user memakai `dummyVehicles`.
class _FakeAdminVehicleService implements VehicleService {
  const _FakeAdminVehicleService();

  /// Kendaraan yang dikembalikan; null berarti [dummyAdminVehicles].
  static List<Vehicle>? vehicles;

  @override
  Future<DataResult<List<Vehicle>>> loadVehicles({
    VehicleStatus? status,
    int limit = 200,
  }) async {
    final List<Vehicle> items = (vehicles ?? dummyAdminVehicles)
        .where((v) => status == null || v.status == status)
        .take(limit)
        .toList();

    return items.isEmpty
        ? const DataResult<List<Vehicle>>.empty()
        : DataResult<List<Vehicle>>.success(items);
  }

  @override
  Future<DataResult<Vehicle>> createVehicle(Vehicle vehicle) async =>
      DataResult<Vehicle>.success(vehicle);

  @override
  Future<DataResult<Vehicle>> updateVehicle(Vehicle vehicle) async =>
      DataResult<Vehicle>.success(vehicle);

  @override
  Future<DataResult<String>> deleteVehicle(String code) async =>
      DataResult<String>.success('Kendaraan dihapus.');
}

/// Peminjaman user versi offline: satu peminjaman sedang berjalan supaya
/// halaman Antrean Saya dan Detail Perjalanan tetap punya isi.
class _FakeUserLoanService implements UserLoanService {
  const _FakeUserLoanService();

  /// Peminjaman yang dikembalikan ke halaman.
  ///
  /// Test bisa menggantinya, misalnya disetel null untuk menguji
  /// empty state Antrean Saya. Bawaannya satu peminjaman sedang berjalan.
  static UserLoan? loan = dummyUserLoan;

  static const UserLoan dummyUserLoan = UserLoan(
    kdPeminjaman: 'PJM-TEST',
    vehicle: Vehicle(
      name: 'Toyota Avanza',
      code: 'M001',
      plateNumber: 'AA 0989 BB',
      type: VehicleType.mobil,
      status: VehicleStatus.digunakan,
      imageAsset: 'assets/img/mobil.png',
      capacity: 4,
    ),
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '21 Sep 2026',
    startTime: '09.00',
    returnDate: '21 Sep 2026',
    returnTime: '15.00',
    destination: 'Bala Desa Gkreeg',
    status: UserLoanStatus.berjalan,
    kdDriver: 'A001',
    driverName: 'Joko',
    driverPhone: '081234567890',
    purpose: 'Kegiatan monitoring lapangan',
    passengerCount: 4,
    trip: UserTrip(
      id: 'PRJ-TEST',
      kmAwal: 45,
      kmAkhir: 90,
      tanggalBerangkat: '21 Sep 2026',
      jamBerangkat: '09:00',
      tanggalKembali: '21 Sep 2026',
      jamKembali: '16:00',
      // Perjalanan sudah punya waktu kembali dan kilometer akhir, jadi
      // statusnya selesai. Perjalanan yang sedang berjalan punya status
      // 'BERANGKAT' dan diuji lewat fake khusus.
      status: 'SELESAI',
    ),
  );

  /// Versi peminjaman setelah perjalanan ditutup: status Selesai dan
  /// jarak terisi dari kilometer yang dikirim.
  static UserLoan selesaiUserLoan({int? km, int? kmAwal}) => UserLoan(
    kdPeminjaman: dummyUserLoan.kdPeminjaman,
    vehicle: dummyUserLoan.vehicle,
    borrowerName: dummyUserLoan.borrowerName,
    borrowerPhone: dummyUserLoan.borrowerPhone,
    startDate: dummyUserLoan.startDate,
    startTime: dummyUserLoan.startTime,
    returnDate: dummyUserLoan.returnDate,
    returnTime: dummyUserLoan.returnTime,
    destination: dummyUserLoan.destination,
    status: UserLoanStatus.selesai,
    kdDriver: dummyUserLoan.kdDriver,
    driverName: dummyUserLoan.driverName,
    driverPhone: dummyUserLoan.driverPhone,
    purpose: dummyUserLoan.purpose,
    passengerCount: dummyUserLoan.passengerCount,
    trip: UserTrip(
      id: 'PRJ-TEST',
      kmAwal: (kmAwal ?? km ?? 0).toDouble(),
      kmAkhir: (km ?? 0).toDouble(),
      tanggalBerangkat: dummyUserLoan.trip.tanggalBerangkat,
      jamBerangkat: dummyUserLoan.trip.jamBerangkat,
      tanggalKembali: dummyUserLoan.trip.tanggalKembali,
      jamKembali: dummyUserLoan.trip.jamKembali,
      status: 'SELESAI',
    ),
  );

  /// Versi peminjaman saat perjalanan sedang berjalan.
  ///
  /// Status perjalanannya `BERANGKAT` dan belum ada waktu kembali, jadi
  /// antrean menampilkan tombol "Detail Perjalanan" yang bisa dibuka User.
  static UserLoan berjalanUserLoan() => UserLoan(
    kdPeminjaman: dummyUserLoan.kdPeminjaman,
    vehicle: dummyUserLoan.vehicle,
    borrowerName: dummyUserLoan.borrowerName,
    borrowerPhone: dummyUserLoan.borrowerPhone,
    startDate: dummyUserLoan.startDate,
    startTime: dummyUserLoan.startTime,
    returnDate: dummyUserLoan.returnDate,
    returnTime: dummyUserLoan.returnTime,
    destination: dummyUserLoan.destination,
    status: UserLoanStatus.berjalan,
    kdDriver: dummyUserLoan.kdDriver,
    driverName: dummyUserLoan.driverName,
    driverPhone: dummyUserLoan.driverPhone,
    purpose: dummyUserLoan.purpose,
    passengerCount: dummyUserLoan.passengerCount,
    trip: UserTrip(
      id: 'PRJ-TEST',
      kmAwal: 45,
      tanggalBerangkat: dummyUserLoan.trip.tanggalBerangkat,
      jamBerangkat: dummyUserLoan.trip.jamBerangkat,
      status: 'BERANGKAT',
    ),
  );

  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async {
    final UserLoan? items = loan;
    return items == null
        ? const DataResult<List<UserLoan>>.empty()
        : DataResult<List<UserLoan>>.success([items]);
  }

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async {
    final UserLoan? items = loan;
    return items == null
        ? const DataResult<UserLoan?>.empty()
        : DataResult<UserLoan?>.success(items);
  }
}

/// Aktivitas Terakhir versi offline: mengembalikan data dummy yang sudah ada
/// supaya tampilan halaman tetap sama seperti sebelumnya.
class _FakeRecentActivityService implements RecentActivityService {
  const _FakeRecentActivityService();

  @override
  Future<DataResult<List<RecentActivityGroup>>> load({
    int limit = RecentActivityService.limitSeluruhRiwayat,
  }) async {
    final List<RecentActivity> semua = <RecentActivity>[
      for (final grup in dummyRecentActivityGroups) ...grup.items,
    ];

    return semua.isEmpty
        ? const DataResult<List<RecentActivityGroup>>.empty()
        : DataResult.success(<RecentActivityGroup>[
            RecentActivityGroup(
              title: dummyRecentActivityGroups.first.title,
              items: semua.take(limit).toList(),
            ),
          ]);
  }

  @override
  Future<DataResult<List<RecentActivity>>> loadLatest({
    int max =
        RecentActivityService.minimalAktivitas +
        RecentActivityService.cadanganAktivitas,
  }) async {
    // Section ringkas di Beranda menampilkan sebanyak yang diminta Beranda,
    // yaitu sebanyak yang muat di layar — bukan dua baris tetap.
    final List<RecentActivity> items = <RecentActivity>[
      for (final grup in dummyRecentActivityGroups) ...grup.items,
    ];

    return items.isEmpty
        ? const DataResult<List<RecentActivity>>.empty()
        : DataResult<List<RecentActivity>>.success(items.take(max).toList());
  }
}

/// Detail satu transaksi pengisian versi offline.
///
/// Baris dicari lewat kode transaksinya, sama seperti versi server, supaya
/// test bisa memastikan halaman detail tidak menampilkan transaksi lain.
class _FakeEnergyTransactionService implements EnergyTransactionService {
  const _FakeEnergyTransactionService();

  @override
  Future<DataResult<EnergyHistory>> loadDetail({
    required String idTransaksi,
    required HistoryEnergyType type,
    String? kdKendaraan,
  }) async {
    final kode = idTransaksi.trim();
    if (kode.isEmpty) {
      return const DataResult<EnergyHistory>.error(
        'Aktivitas ini tidak punya kode transaksi, jadi detailnya tidak bisa '
        'ditampilkan.',
      );
    }

    final List<EnergyHistory> daftar = type == HistoryEnergyType.bbm
        ? dummyBbmHistory
        : dummyElectricHistory;

    for (final record in daftar) {
      if (record.id == kode) {
        return DataResult.success(record);
      }
    }

    return const DataResult<EnergyHistory>.error(
      'Data pengisian ini sudah tidak tersedia di server.',
    );
  }
}

/// Ringkasan Beranda versi offline, dihitung dari data dummy yang sudah ada
/// supaya angka di kartu statistik tetap sama seperti sebelumnya.
class _FakeDashboardService implements DashboardService {
  const _FakeDashboardService();

  @override
  Future<DataResult<DashboardSummary>> load() async {
    int countBy(VehicleStatus status) =>
        dummyVehicles.where((v) => v.status == status).length;

    return DataResult.success(
      DashboardSummary(
        kendaraanTersedia: countBy(VehicleStatus.tersedia),
        kendaraanDigunakan: countBy(VehicleStatus.digunakan),
        kendaraanPerawatan: countBy(VehicleStatus.perawatan),
        kendaraanTotal: dummyVehicles.length,
        pengajuanAktif: dummySubmissions.length,
        menungguPersetujuan: dummyPendingApprovals.length,
        pengajuanDisetujui: 0,
        pengajuanDitolak: 0,
        riwayatPerjalanan: dummyTripHistory.length,
        sedangBerjalan: 0,
        totalKm: 0,
        notifikasiBelumDibaca: 0,
        notifikasiTotal: 0,
      ),
    );
  }
}

/// Mengembalikan kendaraan dummy yang sudah ada di project, supaya test
/// yang memeriksa isi kartu kendaraan tetap punya data.
class _FakeVehicleService implements VehicleService {
  /// Kendaraan yang dikembalikan ke halaman.
  ///
  /// Test bisa menggantinya untuk mensimulasikan perubahan status di
  /// server, misalnya kendaraan yang selesai dipinjam lalu kembali Tersedia.
  /// Null berarti memakai [dummyVehicles].
  static List<Vehicle>? vehicles;

  @override
  Future<DataResult<List<Vehicle>>> loadVehicles({
    VehicleStatus? status,
    int limit = 200,
  }) async {
    final List<Vehicle> vehicles =
        (_FakeVehicleService.vehicles ?? dummyVehicles)
            .where((v) => status == null || v.status == status)
            .take(limit)
            .toList();

    return vehicles.isEmpty
        ? const DataResult.empty()
        : DataResult.success(vehicles);
  }

  @override
  Future<DataResult<Vehicle>> createVehicle(Vehicle vehicle) async =>
      DataResult.success(vehicle);

  @override
  Future<DataResult<Vehicle>> updateVehicle(Vehicle vehicle) async =>
      DataResult.success(vehicle);

  @override
  Future<DataResult<String>> deleteVehicle(String code) async =>
      const DataResult.success('Kendaraan berhasil dihapus.');
}

/// Peminjaman Admin versi offline: daftar dummy dan perubahan status hanya
/// dicatat di memori, tanpa menyentuh server.
class _FakeAdminLoanService implements AdminLoanService {
  @override
  Future<DataResult<List<VehicleLoan>>> loadLoans() async =>
      const DataResult.success(dummyVehicleLoans);

  @override
  Future<DataResult<String>> approve(
    String kdPeminjaman, {
    String? driverId,
  }) async => const DataResult.success('Peminjaman disetujui.');

  @override
  Future<DataResult<String>> reject(
    String kdPeminjaman, {
    String? catatan,
  }) async => const DataResult.success('Peminjaman ditolak.');

  @override
  Future<DataResult<String>> complete(String kdPeminjaman) async =>
      const DataResult.success('Peminjaman selesai.');

  @override
  Future<DataResult<String>> assignDriver(
    String kdPeminjaman,
    String kdDriver,
  ) async => const DataResult.success('Driver ditentukan.');
}

/// Data Diri versi offline: profil dummy yang sudah ada, dan penyimpanan
/// hanya dicatat di memori tanpa menyentuh server.
class _FakeProfileService implements ProfileService {
  const _FakeProfileService();

  /// Catatan unggahan foto profil, dibaca pengujian lewat helper publik.
  static int unggahFotoDipanggil = 0;
  static List<int>? fotoTerakhir;
  static String? namaFileFotoTerakhir;
  static const String fotoProfilUrl =
      'http://localhost/flutterpln_api/uploads/bukti_profil_test.png';

  @override
  Future<DataResult<ProfileData>> load() async => const DataResult.success(
    ProfileData(
      kdUser: 'USR002',
      nama: 'Andi Pratama',
      jabatan: 'Pegawai',
      email: 'andi.pratama@pln.co.id',
      noTelp: '0881 2345 6789',
      unitKerja: 'UP3 Magelang',
      nip: '1908125456709010',
      role: '2',
    ),
  );

  // Server sungguhan mengembalikan data yang baru tersimpan, jadi fake juga
  // mengembalikan nilai yang dikirim, bukan nilai tetap.
  @override
  Future<DataResult<ProfileData>> update({
    String? nama,
    String? noTelp,
    String? email,
    String? unitKerja,
    String? nip,
  }) async => DataResult.success(
    ProfileData(
      kdUser: 'USR002',
      nama: nama ?? 'Andi Pratama',
      jabatan: 'Pegawai',
      email: email ?? 'andi.pratama@pln.co.id',
      noTelp: noTelp ?? '0881 2345 6789',
      unitKerja: unitKerja ?? 'UP3 Magelang',
      nip: nip ?? '1908125456709010',
      role: '2',
    ),
  );

  // Meniru server: unggahan dicatat, lalu profil dikembalikan dengan foto
  // yang baru saja "tersimpan". Foto kosong ditolak seperti di upload.php.
  @override
  Future<DataResult<ProfileData>> uploadFoto({
    required List<int> bytes,
    required String filename,
  }) async {
    unggahFotoDipanggil++;
    fotoTerakhir = bytes;
    namaFileFotoTerakhir = filename;

    if (bytes.isEmpty) {
      return const DataResult.error('Foto kosong. Pilih ulang foto.');
    }

    return DataResult.success(
      ProfileData(
        kdUser: 'USR002',
        nama: 'Andi Pratama',
        jabatan: 'Pegawai',
        email: 'andi.pratama@pln.co.id',
        noTelp: '0881 2345 6789',
        unitKerja: 'UP3 Magelang',
        nip: '1908125456709010',
        role: '2',
        foto: fotoProfilUrl,
      ),
    );
  }
}

/// Isi BBM versi offline: transaksi dianggap berhasil tanpa menyentuh server.
/// Isi BBM dan listrik versi offline.
///
/// Transaksi dianggap berhasil tanpa menyentuh server, tapi kalau
/// [selesaiPerjalanan] true, peminjaman ikut ditandai Selesai supaya
/// Antrean Saya menampilkan status yang sama seperti di server.
class _FakeFuelService implements FuelService {
  const _FakeFuelService();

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
    _tandaiSelesai(km: km, kmAwal: kmAwal, selesai: selesaiPerjalanan);

    return DataResult.success(
      FuelResult(
        kdTransaksi: 'TRX-TEST',
        jenisBbm: kdBbm,
        hargaPerLiter: hargaPerLiter,
        total: liter * hargaPerLiter,
        perjalananSelesai: selesaiPerjalanan,
        kdPerjalanan: 'PRJ-TEST',
      ),
    );
  }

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
    _tandaiSelesai(km: km, kmAwal: kmAwal, selesai: selesaiPerjalanan);

    return DataResult.success(
      ChargingResult(
        kdCharging: 'CHG-TEST',
        golongan: kdTarif,
        tarifPerKwh: 1500,
        total: kwh * 1500,
        perjalananSelesai: selesaiPerjalanan,
        kdPerjalanan: 'PRJ-TEST',
      ),
    );
  }

  @override
  Future<DataResult<UploadResult>> uploadProof({
    String filePath = '',
    List<int>? bytes,
    String kdUser = '',
    String kdPeminjaman = '',
    String jenis = 'bukti_bbm',
    String? filename,
  }) async => const DataResult.success(
    UploadResult(
      namaFile: 'bukti_test.jpg',
      namaAsli: 'bukti.jpg',
      ukuran: 1024,
      url: 'http://localhost/flutterpln_api/uploads/bukti_test.jpg',
    ),
  );

  /// Menandai peminjaman fake selesai, meniru efek server.
  static void _tandaiSelesai({
    required int km,
    int? kmAwal,
    required bool selesai,
  }) {
    if (!selesai) {
      return;
    }

    _FakeUserLoanService.loan = _FakeUserLoanService.selesaiUserLoan(
      km: km,
      kmAwal: kmAwal,
    );
  }
}

/// Master energi versi offline: memakai data yang sama dengan isi database.
class _FakeReferenceService implements ReferenceService {
  const _FakeReferenceService();

  @override
  Future<DataResult<EnergyReference>> load() async => const DataResult.success(
    EnergyReference(
      bbm: [
        BbmOption(kode: 'BBM001', nama: 'PERTAMAX', harga: 15520),
        BbmOption(kode: 'BBM002', nama: 'PERTALITE', harga: 10000),
      ],
      tarif: [
        TarifListrikOption(kode: 'TARIF01', golongan: 'B1', tarifPerKwh: 1500),
      ],
    ),
  );
}

/// Penyelesaian perjalanan versi offline.
///
/// Meniru server: peminjaman ikut ditandai Selesai, sama seperti
/// [_FakeFuelService] saat menyimpan pengisian dengan `selesaiPerjalanan`.
/// Request ini tidak menyertakan liter/kWh apa pun, jadi tidak ada
/// transaksi energi yang dibuat fake.
class _FakeTripService implements TripCompletionService {
  const _FakeTripService();

  @override
  Future<DataResult<String>> selesaikanPerjalanan({
    required String kdKendaraan,
    String? kdPeminjaman,
    int? kmAkhir,
    int? kmAwal,
    String? keterangan,
  }) async {
    _FakeFuelService._tandaiSelesai(
      km: kmAkhir ?? 0,
      kmAwal: kmAwal,
      selesai: true,
    );

    return const DataResult.success('Perjalanan selesai.');
  }
}

/// Driver versi offline: mengembalikan data dummy yang sudah ada.
class _FakeDriverService implements DriverService {
  const _FakeDriverService();

  @override
  Future<DataResult<List<Driver>>> loadDrivers({
    bool hanyaTersedia = false,
  }) async {
    final List<Driver> drivers = dummyDrivers
        .where((d) => !hanyaTersedia || d.isSelectable)
        .toList();

    return drivers.isEmpty
        ? const DataResult.empty()
        : DataResult.success(drivers);
  }

  /// Driver yang "sedang login" untuk widget test.
  static const String kdDriverAktif = 'DRV-001';

  @override
  Future<DataResult<String>> resolveMyDriverCode({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  }) async {
    final String kode = (kdDriver ?? kdDriverAktif).trim();
    return kode.isEmpty
        ? const DataResult<String>.empty()
        : DataResult<String>.success(kode);
  }

  @override
  Future<DataResult<Driver?>> loadMyProfile({String? kdDriver}) async {
    final DataResult<List<Driver>> semua = await loadDrivers();
    for (final Driver d in semua.data ?? const <Driver>[]) {
      if (d.id == (kdDriver ?? kdDriverAktif)) {
        return DataResult<Driver?>.success(d);
      }
    }
    return const DataResult<Driver?>.empty();
  }

  @override
  Future<DataResult<List<UserLoan>>> loadMyTasks({String? kdDriver}) async {
    // Widget test tidak punya peminjaman milik driver, jadi selalu kosong.
    return const DataResult.empty();
  }
}

/// Notifikasi Admin versi offline.
class _FakeAdminNotificationService implements AdminNotificationService {
  const _FakeAdminNotificationService();

  @override
  Future<DataResult<List<AdminNotification>>> load() async {
    final List<AdminNotification> items = buildDummyAdminNotifications();

    return items.isEmpty ? const DataResult.empty() : DataResult.success(items);
  }

  @override
  Future<bool> markAsRead(String kdNotifikasi) async => true;
  @override
  Future<bool> markAllAsRead() async => true;
}

/// Ringkasan Admin versi offline: dihitung dari data dummy yang sudah ada.
class _FakeAdminDashboardService implements AdminDashboardService {
  const _FakeAdminDashboardService();

  @override
  Future<DataResult<AdminDashboardSummary>> load() async => DataResult.success(
    AdminDashboardSummary(
      peminjamanMobil: 5,
      peminjamanMotor: 3,
      menungguDriver: 2,
      menungguBbm: 2,
      menungguDaya: 6,
      disetujuiHariIni: 6,
      kendaraanTersedia: dummyAdminVehicles
          .where((v) => v.status == VehicleStatus.tersedia)
          .length,
      kendaraanDigunakan: dummyAdminVehicles
          .where((v) => v.status == VehicleStatus.digunakan)
          .length,
      kendaraanPerawatan: dummyAdminVehicles
          .where((v) => v.status == VehicleStatus.perawatan)
          .length,
      kendaraanTotal: dummyAdminVehicles.length,
      driverTersedia: dummyDrivers.where((d) => d.isSelectable).length,
      notifikasiBelumDibaca: 2,
      peminjamanTerbaru: dummyAdminLoans,
    ),
  );
}
