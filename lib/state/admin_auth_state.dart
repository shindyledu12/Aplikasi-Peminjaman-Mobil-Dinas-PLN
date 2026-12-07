import 'package:flutter/material.dart';

import '../models/admin_profile.dart';
import '../models/user_role.dart';
import '../services/api_auth_service.dart';
import '../services/sesi_login_store.dart';
import '../utils/api_config.dart';

/// Status login Admin.
///
/// Sengaja terpisah dari `AuthState` milik user supaya role Admin tidak
/// pernah tercampur dengan user biasa. Sumber datanya bisa diganti ke backend
/// memakai [signInWithApi] tanpa mengubah halaman. Sesi Admin juga disimpan
/// ke perangkat oleh [SesiLoginStore] supaya reload atau tab baru tidak
/// langsung keluar; yang menghapus sesi hanya [signOut] (tombol "Keluar").
class AdminAuthState extends ChangeNotifier {
  AdminAuthState({AdminProfile? profile, ApiAuthService? authService})
    : _profile = profile,
      _authService = authService ?? ApiAuthService.create();

  bool _isSignedIn = false;
  bool _isChecking = false;
  AdminProfile? _profile;
  final ApiAuthService _authService;

  String? _role;
  String? _kdUser;

  bool get isSignedIn => _isSignedIn;

  /// True selama proses login ke server sedang berjalan.
  bool get isChecking => _isChecking;

  /// Profil Admin yang sedang login; null kalau belum login.
  AdminProfile? get profile => _profile;

  /// Kode role dari database (`1` = super admin).
  String? get role => _role;

  /// True kalau sesi ini benar-benar milik akun Admin.
  ///
  /// Dipakai penjaga halaman (lihat [SessionGuard]) supaya Dashboard Admin
  /// tidak pernah tampil untuk akun lain.
  bool get isAdmin => UserRoleCode.dariKode(_role) == UserRole.admin;

  /// Kode user dari database (`dt_user.kd_user`).
  String? get kdUser => _kdUser;

  void signIn({AdminProfile? profile}) {
    _isSignedIn = true;
    _profile = profile ?? dummyAdminProfile;

    // State ini hanya dipakai untuk area Admin, jadi sesi lokal selalu
    // ditandai sebagai role Admin. Tanpa ini, penjaga halaman menganggap sesi
    // ini belum berhak dan mengembalikan pengguna ke Login.
    _role = UserRole.admin.kode;
    notifyListeners();
  }

  /// Menerima hasil login yang sudah diverifikasi backend.
  ///
  /// Dipakai oleh halaman Login terpadu: kredensial dicek satu kali oleh
  /// [AuthState], lalu hasil yang sama diteruskan ke sini. Jadi area Admin
  /// tidak punya proses autentikasi kedua, dan role yang dipakai tetap role
  /// yang tersimpan di database.
  ///
  /// Hanya menerima akun `role = '1'`. Hasil lain diabaikan supaya state
  /// Admin tidak pernah terisi oleh akun non-Admin.
  void adopsi(LoginResult result) {
    if (result.userRole != UserRole.admin) {
      return;
    }

    _kdUser = result.kdUser;
    _role = result.role;
    _profile = result.toAdminProfile();
    _isSignedIn = true;

    if (_profile != null) {
      SesiLoginStore.simpan(_isiSesi());
    }

    notifyListeners();
  }

  /// Login ke backend dan hanya menerima akun dengan `role = '1'`.
  ///
  /// Mengembalikan pesan error bila gagal, atau `null` kalau berhasil.
  Future<String?> signInWithApi(String user, String password) async {
    _isChecking = true;
    notifyListeners();

    final result = await _authService.loginAdmin(
      user: user,
      password: password,
    );

    _isChecking = false;

    if (result.isError || result.data == null) {
      notifyListeners();
      return result.errorMessage ?? 'Login gagal.';
    }

    // Kode role diperiksa lagi di sini karena state ini yang dipakai untuk
    // membuka halaman Admin.
    final LoginResult login = result.data!;
    if (login.userRole != UserRole.admin) {
      notifyListeners();
      return 'Akun ini bukan akun Admin.';
    }

    _kdUser = login.kdUser;
    _role = login.role;
    _profile = login.toAdminProfile();
    _isSignedIn = true;

    // Sesi disimpan ke perangkat supaya reload atau tab baru tidak langsung
    // keluar; hanya signOut() yang menghapusnya.
    await SesiLoginStore.simpan(_isiSesi());

    notifyListeners();
    return null;
  }

  /// Isi sesi login Admin untuk [SesiLoginStore.simpan].
  Map<String, dynamic> _isiSesi() => <String, dynamic>{
    'tipe': 'admin',
    'kd_user': _kdUser ?? '',
    'role': _role ?? '',
    'profil': _profilKeSesi(_profile!),
  };

  /// Mengisi state dari sesi yang tersimpan di perangkat (dipakai layar awal
  /// saat aplikasi dibuka kembali, misalnya setelah reload) supaya Admin tidak
  /// perlu login lagi selama belum menekan tombol "Keluar". Data terakhir
  /// dipakai apa adanya tanpa memanggil server.
  void pulihkanSesi(Map<String, dynamic> isi) {
    final dynamic profil = isi['profil'];
    _kdUser = '${isi['kd_user'] ?? ''}';
    _role = '${isi['role'] ?? ''}';
    _profile = profil is Map<String, dynamic>
        ? _profilDariSesi(profil)
        : dummyAdminProfile;
    _isSignedIn = true;
    notifyListeners();
  }

  /// Perbarui data profil yang sedang login.
  ///
  /// Dipakai halaman Data Diri Admin. Karena profil disimpan di state ini,
  /// halaman Profil otomatis ikut berubah setelah disimpan.
  void updateProfile(AdminProfile profile) {
    if (!identical(_profile, profile)) {
      _profile = profile;
    }
    if (_isSignedIn && _profile != null) {
      SesiLoginStore.simpan(_isiSesi());
    }
    notifyListeners();
  }

  /// Hapus session Admin. Dipakai tombol "Keluar" di halaman Profil Admin.
  void signOut() {
    _isSignedIn = false;
    _profile = null;
    _role = null;
    _kdUser = null;

    // Sesi dihapus dari penyimpanan perangkat supaya pembukaan aplikasi
    // berikutnya kembali ke layar awal, bukan masuk lagi sebagai akun ini.
    SesiLoginStore.hapus();

    notifyListeners();
  }
}

/// Mengubah profil Admin menjadi bagian dari sesi tersimpan.
Map<String, dynamic> _profilKeSesi(AdminProfile profil) => <String, dynamic>{
  'name': profil.name,
  'role': profil.role,
  'phone': profil.phone,
  'email': profil.email,
  'avatar_asset': profil.avatarAsset,
  'avatar_url': profil.avatarUrl,
};

/// Membaca kembali profil Admin dari sesi tersimpan oleh [_profilKeSesi].
AdminProfile _profilDariSesi(Map<String, dynamic> isi) => AdminProfile(
  name: '${isi['name'] ?? ''}',
  role: '${isi['role'] ?? ''}',
  phone: '${isi['phone'] ?? ''}',
  email: '${isi['email'] ?? ''}',
  avatarAsset: '${isi['avatar_asset'] ?? 'assets/img/profil.jpg'}',
  avatarUrl: ApiConfig.urlFotoProfil('${isi['avatar_url'] ?? ''}'),
);

class AdminAuthStateScope extends InheritedNotifier<AdminAuthState> {
  const AdminAuthStateScope({
    super.key,
    required AdminAuthState state,
    required super.child,
  }) : super(notifier: state);

  static AdminAuthState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AdminAuthStateScope>();
    assert(scope != null, 'AdminAuthStateScope tidak ditemukan pada context.');
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman tetap bisa dibuka tanpa scope
  /// (misalnya saat test atau pratinjau).
  static AdminAuthState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AdminAuthStateScope>()
      ?.notifier;
}
