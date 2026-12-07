import 'package:flutter/material.dart';

import '../data/admin_dashboard_data.dart';
import '../models/admin_dashboard.dart';
import '../services/api_admin_dashboard_service.dart';

/// Sumber data ringkasan Beranda Admin.
///
/// Dipeakai satu kali oleh seluruh halaman Admin, jadi angka pada kartu
/// statistik dan daftar peminjaman terbaru selalu sama dengan database.
class AdminDashboardState extends ChangeNotifier {
  AdminDashboardState({
    AdminDashboardSummary? summary,
    AdminDashboardService? service,
  }) : _summary = summary ?? const AdminDashboardSummary.empty(),
       _service = service,
       _stats = dummyAdminStats,
       _loans = dummyAdminLoans;

  AdminDashboardSummary _summary;
  final AdminDashboardService? _service;

  List<AdminStat> _stats;
  List<AdminLoan> _loans;

  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  /// Kartu statistik sesuai desain Beranda Admin.
  List<AdminStat> get stats => List<AdminStat>.unmodifiable(_stats);

  /// Peminjaman terbaru untuk section di Beranda Admin.
  List<AdminLoan> get loans => List<AdminLoan>.unmodifiable(_loans);

  /// Ringkasan lengkap, dipakai halaman lain kalau butuh angka-mentah.
  AdminDashboardSummary get summary => _summary;

  bool get isLoading => _isLoading;

  /// Pesan error terakhir dari server, kalau ada.
  String? get errorMessage => _errorMessage;

  /// True kalau daftar sudah pernah berhasil dimuat dari server.
  bool get hasLoadedFromServer => !_isLoading && _errorMessage == null;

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

  AdminDashboardService _serviceOrDefault() =>
      _service ?? ApiAdminDashboardService.create();

  /// Mengambil ringkasan dari `dashboard_admin.php`.
  ///
  /// Kalau server mengembalikan daftar kosong, angka terakhir tetap dipakai
  /// supaya halaman tidak ikut kosong. Mengembalikan pesan error, atau `null`
  /// kalau berhasil.
  Future<String?> load() async {
    _isLoading = true;
    _errorMessage = null;
    _notify();

    final result = await _serviceOrDefault().load();

    _isLoading = false;

    if (result.isError || result.data == null) {
      _errorMessage = result.errorMessage ?? 'Gagal memuat ringkasan.';
      _notify();
      return _errorMessage;
    }

    final data = result.data!;
    _summary = data;

    // Selalu pakai data dari server; dummy hanya dipakai sebelum
    // load pertama berhasil.
    _stats = data.stats;
    _loans = data.peminjamanTerbaru;

    _notify();
    return null;
  }

  /// Kartu statistik dengan nilai tertentu, untuk test dan pratinjau.
  set stats(List<AdminStat> value) {
    _stats = value;
    _notify();
  }

  /// Daftar peminjaman terbaru dengan nilai tertentu, untuk test dan pratinjau.
  set loans(List<AdminLoan> value) {
    _loans = value;
    _notify();
  }
}

class AdminDashboardStateScope extends InheritedNotifier<AdminDashboardState> {
  const AdminDashboardStateScope({
    super.key,
    required AdminDashboardState state,
    required super.child,
  }) : super(notifier: state);

  static AdminDashboardState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminDashboardStateScope>();
    assert(scope != null, 'AdminDashboardStateScope tidak ditemukan.');
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman tetap bisa dibuka tanpa scope
  /// (misalnya saat test atau pratinjau).
  static AdminDashboardState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminDashboardStateScope>()
      ?.notifier;
}
