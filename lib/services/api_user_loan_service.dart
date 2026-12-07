import '../models/user_loan.dart';
import '../models/vehicle.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Kontrak sumber data peminjaman milik user biasa.
///
/// Dipakai halaman Antrean Saya dan halaman Detail Perjalanan supaya
/// keduanya membaca data yang sama dari `dt_peminjaman`.
abstract class UserLoanService {
  /// Semua peminjaman milik seorang user, terbaru lebih dulu.
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman});

  /// Peminjaman yang sedang berjalan; null kalau tidak ada.
  Future<DataResult<UserLoan?>> loadActiveLoan();
}

/// Service [UserLoanService] yang membaca `peminjaman.php`.
class ApiUserLoanService implements UserLoanService {
  ApiUserLoanService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user dari database (`dt_user.kd_user`).
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static UserLoanService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static UserLoanService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiUserLoanService(kdUser: kdUser);

  @override
  Future<DataResult<List<UserLoan>>> loadLoans({String? kdPeminjaman}) async {
    final bool hasUser = kdUser != null && kdUser!.trim().isNotEmpty;
    final bool hasPeminjaman = kdPeminjaman != null && kdPeminjaman.trim().isNotEmpty;
    if (!hasUser && !hasPeminjaman) {
      return const DataResult<List<UserLoan>>.empty();
    }

    try {
      final Map<String, dynamic> body = await _client.get(
        'peminjaman.php',
        query: {
          if (hasUser) 'kd_user': kdUser!.trim(),
          if (hasPeminjaman) 'kd_peminjaman': kdPeminjaman.trim(),
        },
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult<List<UserLoan>>.error(
          'Data peminjaman tidak terbaca.',
        );
      }

      final loans = data
          .whereType<Map<String, dynamic>>()
          .map(_parse)
          .whereType<UserLoan>()
          .toList();

      return loans.isEmpty
          ? const DataResult<List<UserLoan>>.empty()
          : DataResult<List<UserLoan>>.success(loans);
    } on ApiException catch (e) {
      return DataResult<List<UserLoan>>.error(e.message);
    }
  }

  @override
  Future<DataResult<UserLoan?>> loadActiveLoan() async {
    final DataResult<List<UserLoan>> hasil = await loadLoans();

    if (hasil.isError) {
      return DataResult<UserLoan?>.error(
        hasil.errorMessage ?? 'Gagal memuat peminjaman.',
      );
    }

    // Status berurutan dari yang paling "baru": sedang berjalan dulu, lalu
    // antrean, baru masih menunggu persetujuan.
    final List<UserLoan> loans = hasil.data ?? const <UserLoan>[];
    for (final loan in loans) {
      if (loan.sedangBerjalan) {
        return DataResult<UserLoan?>.success(loan);
      }
    }
    for (final loan in loans) {
      if (loan.status == UserLoanStatus.antrean) {
        return DataResult<UserLoan?>.success(loan);
      }
    }
    for (final loan in loans) {
      if (loan.status == UserLoanStatus.menunggu) {
        return DataResult<UserLoan?>.success(loan);
      }
    }

    // Tidak ada yang aktif. Kalau ada perjalanan yang baru saja selesai atau
    // pengajuan terbaru yang ditolak, tetap dikembalikan supaya antrean bisa
    // menampilkan status dan keterangan terbarunya alih-alih halaman kosong.
    // Datanya diurutkan terbaru lebih dulu, jadi yang dipakai adalah yang
    // paling baru.
    for (final loan in loans) {
      if (loan.status == UserLoanStatus.selesai ||
          loan.status == UserLoanStatus.ditolak) {
        return DataResult<UserLoan?>.success(loan);
      }
    }

    // Tidak ada apa pun: null berarti halaman Antrean menampilkan
    // empty state, bukan error.
    return const DataResult<UserLoan?>.empty();
  }

  static UserLoan? _parse(Map<String, dynamic> json) {
    final kdPeminjaman = _teks(json['kd_peminjaman']);
    if (kdPeminjaman.isEmpty) {
      return null;
    }

    final tipe = '${json['vehicleType'] ?? 'mobil'}' == 'motor'
        ? VehicleType.motor
        : VehicleType.mobil;

    return UserLoan(
      kdPeminjaman: kdPeminjaman,
      vehicle: Vehicle(
        name: _teks(json['vehicleName'], '-'),
        code: _teks(json['vehicleCode']),
        plateNumber: _teks(json['plateNumber'], '-'),
        type: tipe,
        // Status kendaraan tidak ikut di respons ini; yang dipakai di
        // Antrean Saya adalah status peminjaman.
        status: VehicleStatus.digunakan,
        imageAsset: tipe == VehicleType.motor
            ? 'assets/img/motor.jpeg'
            : 'assets/img/mobil.png',
        capacity: _angka(json['kapasitas']),
      ),
      borrowerName: _teks(json['borrowerName'], '-'),
      borrowerPhone: _teks(json['borrowerPhone'], '-'),
      startDate: _teks(json['startDate'], '-'),
      startTime: _teks(json['startTime'], '-'),
      returnDate: _teks(json['returnDate'], '-'),
      returnTime: _teks(json['returnTime'], '-'),
      destination: _teks(json['tujuan'], '-'),
      status: UserLoanStatus.fromKode(
        json['status_kode'],
        // Label dari server lebih dipercaya daripada kode, supaya daftar
        // kode di aplikasi tidak jadi dua sumber kebenaran.
        label: json['status'],
      ),
      kdUser: _nullable(json['kd_user']),
      kdDriver: _nullable(json['kd_driver']),
      driverName: _nullable(json['driverName']),
      driverPhone: _nullable(
        json['driverPhone'] ?? json['no_telp_driver'] ?? json['no_telp'] ?? json['telp_driver'],
      ),
      purpose: _nullable(json['keperluan']),
      passengerCount: _angka(json['jumlah_penumpang']),
      lokasiJemput: _nullable(json['lokasi_jemput'] ?? json['pickupLocation']),
      jarakKm: _desimal(json['jarak_km'] ?? json['jarakKm']),
      statusPengisian: StatusPengisian.fromKode(json['statusPengisian']),
      trip: _parseTrip(json['perjalanan']),
      catatan: _nullable(json['catatan'] ?? json['alasan_penolakan']),
    );
  }

  static UserTrip _parseTrip(Object? json) {
    if (json is! Map<String, dynamic>) {
      return UserTrip.kosong;
    }

    return UserTrip(
      id: _nullable(json['id']),
      kmAwal: _desimal(json['kmAwal']),
      kmAkhir: _desimal(json['kmAkhir']),
      tanggalBerangkat: _teks(json['tanggalBerangkat'], '-'),
      jamBerangkat: _teks(json['jamBerangkat'], '-'),
      tanggalKembali: _teks(json['tanggalKembali'], '-'),
      jamKembali: _teks(json['jamKembali'], '-'),
      status: _nullable(json['status']),
      keterangan: _nullable(json['keterangan']),
    );
  }

  static String _teks(Object? value, [String fallback = '']) {
    final text = '$value'.trim();
    if (text.isEmpty || text == 'null') {
      return fallback;
    }
    return text;
  }

  static String? _nullable(Object? value) {
    final text = _teks(value);
    return text.isEmpty || text == '-' ? null : text;
  }

  static int? _angka(Object? value) {
    if (value == null) {
      return null;
    }
    return int.tryParse('$value'.trim());
  }

  static double? _desimal(Object? value) {
    if (value == null) {
      return null;
    }

    final text = '$value'.trim();
    if (text.isEmpty || text == 'null') {
      return null;
    }

    return double.tryParse(text);
  }
}
