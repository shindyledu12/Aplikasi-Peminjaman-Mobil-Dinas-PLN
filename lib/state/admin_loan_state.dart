import 'package:flutter/material.dart';

import '../data/driver_data.dart';
import '../data/vehicle_loan_data.dart';
import '../models/admin_dashboard.dart';
import '../models/driver.dart';
import '../models/vehicle_loan.dart';
import '../services/api_admin_loan_service.dart';
import '../services/api_driver_service.dart';
import '../services/data_result.dart';

/// Sumber data tunggal untuk halaman peminjaman Admin.
///
/// Beranda Admin, Daftar Peminjaman, halaman Detail, dan Konfirmasi Driver
/// semuanya membaca dan menulis lewat state ini berdasarkan `id` peminjaman,
/// jadi perubahan status atau driver langsung terlihat di semua halaman dan
/// tidak hilang saat berpindah halaman.
///
/// Perubahan status dicatat lebih dulu di state supaya halaman terasa cepat,
/// lalu dikirim ke server. Kalau server menolak, status dikembalikan seperti
/// semula dan pesan errornya dikembalikan ke pemanggil.
class AdminLoanState extends ChangeNotifier {
  AdminLoanState({
    List<VehicleLoan>? loans,
    AdminLoanService? service,
    DriverService? driverService,
  }) : _loans = List<VehicleLoan>.of(loans ?? dummyVehicleLoans),
       _service = service,
       _driverService = driverService,
       _drivers = dummyDrivers;

  final List<VehicleLoan> _loans;

  /// Null berarti memakai service HTTP ke backend.
  final AdminLoanService? _service;

  /// Service driver; null berarti memakai service HTTP ke backend.
  final DriverService? _driverService;

  List<Driver> _drivers = const <Driver>[];
  bool _disposed = false;

  /// Driver yang dimuat dari `dt_driver`.
  List<Driver> get drivers => List<Driver>.unmodifiable(_drivers);

  /// Mengganti daftar driver tanpa server; dipakai widget test.
  void setDriversForTest(List<Driver> value) {
    _drivers = value;
    _notify();
  }

  bool _isLoading = false;
  bool _isSyncing = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;

  /// True selama status sedang dikirim ke server.
  bool get isSyncing => _isSyncing;

  /// Pesan error terakhir dari server, kalau ada.
  String? get errorMessage => _errorMessage;

  List<VehicleLoan> get loans => List<VehicleLoan>.unmodifiable(_loans);

  /// Service yang aktif: instance yang diberikan, atau service HTTP biasa.
  AdminLoanService _serviceOrDefault() =>
      _service ?? ApiAdminLoanService.create();

  /// Mengambil daftar peminjaman dari server.
  ///
  /// Mengembalikan pesan error bila gagal, atau `null` kalau berhasil.
  Future<String?> load() async {
    _isLoading = true;
    _notify();

    final result = await _serviceOrDefault().loadLoans();

    _isLoading = false;
    _errorMessage = null;

    if (result.isError) {
      _errorMessage = result.errorMessage;
      _notify();
      return _errorMessage;
    }

    final data = result.data;
    if (data != null && data.isNotEmpty) {
      _loans
        ..clear()
        ..addAll(data);
    }

    _notify();
    return null;
  }

  /// Mengambil daftar driver dari `dt_driver`.
  ///
  /// Kalau server mengembalikan daftar kosong, driver lama tetap dipakai
  /// supaya halaman Konfirmasi Driver tidak langsung kosong.
  Future<String?> loadDrivers({bool hanyaTersedia = false}) async {
    final DriverService service = _driverService ?? ApiDriverService.create();

    final result = await service.loadDrivers(hanyaTersedia: hanyaTersedia);

    if (result.isError) {
      return result.errorMessage;
    }

    final data = result.data;
    if (data != null && data.isNotEmpty) {
      _drivers = data;
      _notify();
    }

    return null;
  }

  /// Notifikasi yang aman dipanggil dari callback async.
  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Mencari peminjaman berdasarkan id; dipakai halaman detail agar selalu
  /// menampilkan data terbaru dari state.
  VehicleLoan? byId(String id) {
    for (final loan in _loans) {
      if (loan.id == id) {
        return loan;
      }
    }
    return null;
  }

  void _replace(String id, VehicleLoan Function(VehicleLoan) update) {
    final index = _loans.indexWhere((loan) => loan.id == id);
    if (index == -1) {
      return;
    }
    _loans[index] = update(_loans[index]);
    _notify();
  }

  /// Menetapkan driver untuk sebuah peminjaman mobil.
  Future<String?> setDriver(String loanId, String driverId) async {
    Driver? matched;
    for (final d in _drivers) {
      if (d.id.toLowerCase() == driverId.toLowerCase()) {
        matched = d;
        break;
      }
    }

    _replace(
      loanId,
      (loan) => loan.copyWith(
        driverId: driverId,
        driverName: matched?.name ?? loan.driverName,
        driverPhone: matched?.phone ?? loan.driverPhone,
      ),
    );
    return _kirim(() => _serviceOrDefault().assignDriver(loanId, driverId));
  }

  /// Menyetujui peminjaman. Untuk mobil, [driverId] wajib diisi.
  Future<String?> approve(String loanId, {String? driverId}) async {
    final sebelumnya = byId(loanId);
    Driver? matched;
    if (driverId != null) {
      for (final d in _drivers) {
        if (d.id.toLowerCase() == driverId.toLowerCase()) {
          matched = d;
          break;
        }
      }
    }

    _replace(
      loanId,
      (loan) => loan.copyWith(
        status: AdminLoanStatus.disetujui,
        driverId: driverId ?? loan.driverId,
        driverName: matched?.name ?? loan.driverName,
        driverPhone: matched?.phone ?? loan.driverPhone,
      ),
    );

    final vehicle = sebelumnya?.vehicle;
    final List<VehicleLoan> autoRejectedOld = [];

    // Otomatis tolak pengajuan lain untuk kendaraan yang sama yang masih menunggu
    if (vehicle != null) {
      for (int i = 0; i < _loans.length; i++) {
        final other = _loans[i];
        if (other.id != loanId && other.isWaiting) {
          final isSameVehicle = (other.vehicle.code.isNotEmpty &&
                  other.vehicle.code.toLowerCase() ==
                      vehicle.code.toLowerCase()) ||
              (other.vehicle.plateNumber.isNotEmpty &&
                  other.vehicle.plateNumber != '-' &&
                  other.vehicle.plateNumber.toLowerCase() ==
                      vehicle.plateNumber.toLowerCase()) ||
              (other.vehicle.name.toLowerCase() == vehicle.name.toLowerCase());
          if (isSameVehicle) {
            autoRejectedOld.add(other);
            _loans[i] = other.copyWith(status: AdminLoanStatus.ditolak);
          }
        }
      }
      if (autoRejectedOld.isNotEmpty) {
        _notify();
      }
    }

    final error = await _kirim(
      () => _serviceOrDefault().approve(loanId, driverId: driverId),
    );

    // Status dan driver dikembalikan kalau server menolak.
    if (error != null && sebelumnya != null) {
      _replace(loanId, (_) => sebelumnya);
      for (final old in autoRejectedOld) {
        _replace(old.id, (_) => old);
      }
    }

    return error;
  }

  /// Menolak peminjaman.
  Future<String?> reject(String loanId, {String? catatan}) async {
    final sebelumnya = byId(loanId);

    _replace(loanId, (loan) => loan.copyWith(status: AdminLoanStatus.ditolak));

    final error = await _kirim(
      () => _serviceOrDefault().reject(loanId, catatan: catatan),
    );

    if (error != null && sebelumnya != null) {
      _replace(loanId, (_) => sebelumnya);
    }

    return error;
  }

  /// Menjalankan perubahan ke server dan mengembalikan pesan error, atau
  /// `null` kalau berhasil.
  Future<String?> _kirim(Future<DataResult<String>> Function() action) async {
    _isSyncing = true;
    _errorMessage = null;

    final result = await action();

    _isSyncing = false;

    if (result.isError) {
      _errorMessage = result.errorMessage;
    }

    _notify();
    return result.isError ? result.errorMessage : null;
  }

  /// Mengembalikan ke daftar awal (dipakai test dan tombol batal).
  void reset() {
    _loans
      ..clear()
      ..addAll(dummyVehicleLoans);
    _notify();
  }
}

class AdminLoanStateScope extends InheritedNotifier<AdminLoanState> {
  const AdminLoanStateScope({
    super.key,
    required AdminLoanState state,
    required super.child,
  }) : super(notifier: state);

  static AdminLoanState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminLoanStateScope>();
    assert(scope != null, 'AdminLoanStateScope tidak ditemukan pada context.');
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman tetap bisa dibuka tanpa scope
  /// (misalnya saat test atau pratinjau).
  static AdminLoanState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminLoanStateScope>()
      ?.notifier;
}

/// Driver default untuk [loan], kalau mobil sudah punya driver yang ditentukan.
///
/// Sumbernya [AdminLoanState.drivers] yang berasal dari `dt_driver`, bukan
/// data dummy, supaya driver yang muncul sama dengan data di server.
Driver? defaultDriverOf(AdminLoanState state, VehicleLoan loan) {
  final List<Driver> daftar =
      state.drivers.isNotEmpty ? state.drivers : dummyDrivers;

  final String? id =
      loan.driverId ?? defaultDriverByVehicleCode[loan.vehicle.code];
  if (id != null && id.isNotEmpty) {
    for (final driver in daftar) {
      if (driver.id.toLowerCase() == id.toLowerCase()) {
        return driver;
      }
    }
    for (final driver in dummyDrivers) {
      if (driver.id.toLowerCase() == id.toLowerCase()) {
        return driver;
      }
    }
  }

  // Cek jika nama driver pada peminjaman cocok dengan driver di daftar
  if (loan.driverName != null &&
      loan.driverName!.isNotEmpty &&
      loan.driverName != '-') {
    for (final driver in daftar) {
      if (driver.name.toLowerCase() == loan.driverName!.toLowerCase()) {
        return driver;
      }
    }
    for (final driver in dummyDrivers) {
      if (driver.name.toLowerCase() == loan.driverName!.toLowerCase()) {
        return driver;
      }
    }
  }

  final defaultDriver = defaultDriverFor(loan.vehicle, drivers: daftar);
  if (defaultDriver != null) {
    return defaultDriver;
  }

  // Fallback: Jika nama driver tersimpan di loan, kembalikan instance Driver
  if (loan.driverName != null &&
      loan.driverName!.isNotEmpty &&
      loan.driverName != '-') {
    return Driver(
      id: loan.driverId ?? '',
      name: loan.driverName!,
      status: DriverStatus.available,
      phone: loan.driverPhone ?? '',
    );
  }

  return null;
}
