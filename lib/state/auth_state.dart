import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../services/api_auth_service.dart';
import '../services/sesi_login_store.dart';
import '../utils/api_config.dart';

/// Status login user.
///
/// Sumber data awalnya masih lokal, lalu bisa diganti ke backend memakai
/// [signInWithApi] tanpa mengubah halaman mana pun. Selain di memori, sesi
/// login juga disimpan ke perangkat oleh [SesiLoginStore] supaya reload atau
/// tab baru tidak langsung mengeluarkan pengguna; yang menghapus sesi hanya
/// [signOut] (tombol "Keluar").
class AuthState extends ChangeNotifier {
  AuthState({UserProfile? user, ApiAuthService? authService})
    : _user = user,
      _authService = authService ?? ApiAuthService.create();

  bool _isSignedIn = false;
  bool _isChecking = false;
  UserProfile? _user;
  final ApiAuthService _authService;

  bool get isSignedIn => _isSignedIn;

  /// True selama proses login ke server sedang berjalan.
  bool get isChecking => _isChecking;

  /// Pengguna yang sedang login; null kalau belum login.
  UserProfile? get user => _user;

  /// Kode role dari database (`1` = admin, `2` = user biasa, `3` = driver).
  String? get role => _role;
  String? _role;

  /// Peran akun yang sedang login, dibaca dari kode role di database.
  ///
  /// Ini sumber kebenaran tunggal untuk menentukan halaman mana yang boleh
  /// dibuka. Null berarti belum login atau kodenya tidak dikenal.
  UserRole? get userRole => UserRoleCode.dariKode(_role);

  /// True kalau akun yang sedang login adalah Admin.
  bool get isAdmin => userRole == UserRole.admin;

  /// True kalau akun yang sedang login adalah peminjam biasa.
  bool get isUser => userRole == UserRole.user;

  /// True kalau akun yang sedang login punya role Driver.
  ///
  /// Dipakai setelah login untuk membuka area Driver sebagai gantinya shell
  /// user, dan saat memulihkan sesi dari penyimpanan perangkat.
  bool get isDriver => userRole == UserRole.driver;

  /// Kode driver dari `dt_driver`; null untuk akun selain Driver.
  String? get kdDriver => _kdDriver;
  String? _kdDriver;

  /// Hasil login terakhir yang sudah diverifikasi backend.
  ///
  /// Disimpan supaya halaman login bisa meneruskan data yang sama ke
  /// [AdminAuthState] tanpa memanggil API sekali lagi — sehingga seluruh role
  /// memakai satu proses autentikasi yang sama.
  LoginResult? get lastLoginResult => _lastLoginResult;
  LoginResult? _lastLoginResult;

  /// Kode user dari database (`dt_user.kd_user`).
  String? get kdUser => _kdUser;
  String? _kdUser;

  /// Memakai sesi lokal tanpa memanggil backend.
  ///
  /// Dipakai saat area ini belum punya akun dari server. [role] menentukan
  /// halaman mana yang boleh dibuka; default-nya User karena state ini milik
  /// area peminjam. Akun Driver dan Admin selalu lewat [signInWithApi] supaya
  /// role-nya benar-benar berasal dari database.
  void signIn({
    UserProfile? user,
    UserRole role = UserRole.user,
    String? kdUser,
  }) {
    _isSignedIn = true;
    _user = user ?? dummyUserProfile;
    _role = role.kode;
    _kdUser = kdUser;
    notifyListeners();
  }

  /// Login ke backend dan menyimpan profil yang dikembalikan database.
  ///
  /// Mengembalikan pesan error bila gagal, atau `null` kalau berhasil.
  /// [expectAdmin] dipakai halaman Admin supaya akun biasa tidak bisa masuk.
  Future<String?> signInWithApi(
    String user,
    String password, {
    bool expectAdmin = false,
  }) async {
    _isChecking = true;
    notifyListeners();

    final result = expectAdmin
        ? await _authService.loginAdmin(user: user, password: password)
        : await _authService.loginUser(user: user, password: password);

    _isChecking = false;

    if (result.isError || result.data == null) {
      notifyListeners();
      return result.errorMessage ?? 'Login gagal.';
    }

    // Kode role harus dikenal sebelum sesi dibuat. Akun dengan role yang
    // tidak terdaftar ditolak di sini, bukan dibiarkan masuk lalu jatuh ke
    // halaman role lain.
    final LoginResult login = result.data!;
    final UserRole? peran = login.userRole;
    if (peran == null) {
      _clear();
      notifyListeners();
      return UserRoleCode.pesanRoleTidakDikenal;
    }

    _kdUser = login.kdUser;
    _role = login.role;
    _kdDriver = login.isDriver ? login.kdDriver : null;
    _lastLoginResult = login;
    _user = login.toUserProfile();
    _isSignedIn = true;

    // Sesi disimpan ke perangkat supaya reload atau tab baru tidak langsung
    // keluar; hanya signOut() yang menghapusnya.
    await SesiLoginStore.simpan(_isiSesi());

    notifyListeners();
    return null;
  }

  /// Isi sesi login untuk [SesiLoginStore.simpan].
  ///
  /// `tipe` ditulis sesuai role agar layar awal saat aplikasi dibuka kembali
  /// bisa mengembalikan pengguna ke shell yang sama. Admin memakai 'admin'
  /// supaya sesinya dipulihkan ke [AdminAuthState].
  Map<String, dynamic> _isiSesi() => <String, dynamic>{
    'tipe': switch (userRole) {
      UserRole.admin => 'admin',
      UserRole.driver => 'driver',
      _ => 'user',
    },
    'kd_user': _kdUser ?? '',
    'role': _role ?? '',
    'kd_driver': _kdDriver ?? '',
    'profil': _profilKeSesi(_user!),
  };

  /// Mengisi state dari sesi yang tersimpan di perangkat (dipakai layar awal
  /// saat aplikasi dibuka kembali, misalnya setelah reload) supaya pengguna
  /// tidak perlu login lagi selama belum menekan tombol "Keluar". Data
  /// terakhir dipakai apa adanya tanpa memanggil server.
  void pulihkanSesi(Map<String, dynamic> isi) {
    final dynamic profil = isi['profil'];
    _kdUser = '${isi['kd_user'] ?? ''}';
    _role = '${isi['role'] ?? ''}';
    _kdDriver = '${isi['kd_driver'] ?? ''}'.trim().isEmpty
        ? null
        : '${isi['kd_driver']}';
    _user = profil is Map<String, dynamic>
        ? _profilDariSesi(profil)
        : dummyUserProfile;
    _isSignedIn = true;
    notifyListeners();
  }

  /// Menghapus seluruh data sesi tanpa menyentuh penyimpanan perangkat.
  ///
  /// Dipakai saat login ditolak karena role tidak dikenal, supaya tidak ada
  /// sisa sesi dari percobaan sebelumnya.
  void _clear() {
    _isSignedIn = false;
    _user = null;
    _role = null;
    _kdUser = null;
    _kdDriver = null;
    _lastLoginResult = null;
  }

  /// Perbarui data pengguna yang sedang login.
  ///
  /// Dipakai halaman Data Diri. Karena profil disimpan di state ini, halaman
  /// Profil otomatis ikut berubah setelah perubahan disimpan.
  void updateUser(UserProfile user) {
    if (!identical(_user, user)) {
      _user = user;
    }
    if (_isSignedIn && _user != null) {
      SesiLoginStore.simpan(_isiSesi());
    }
    notifyListeners();
  }

  /// Hapus session lokal. Dipakai tombol "Keluar" di halaman Profil.
  void signOut() {
    _clear();

    // Sesi dihapus dari penyimpanan perangkat supaya pembukaan aplikasi
    // berikutnya kembali ke layar awal, bukan masuk lagi sebagai akun ini.
    SesiLoginStore.hapus();

    notifyListeners();
  }
}

/// Mengubah profil menjadi bagian dari sesi tersimpan.
Map<String, dynamic> _profilKeSesi(UserProfile profil) => <String, dynamic>{
  'name': profil.name,
  'status': profil.status,
  'nip': profil.nip,
  'unit': profil.unit,
  'phone': profil.phone,
  'email': profil.email,
  'avatar_asset': profil.avatarAsset,
  'avatar_url': profil.avatarUrl,
};

/// Membaca kembali profil dari sesi tersimpan oleh [_profilKeSesi].
UserProfile _profilDariSesi(Map<String, dynamic> isi) => UserProfile(
  name: '${isi['name'] ?? ''}',
  status: '${isi['status'] ?? ''}',
  nip: '${isi['nip'] ?? ''}',
  unit: '${isi['unit'] ?? ''}',
  phone: '${isi['phone'] ?? ''}',
  email: '${isi['email'] ?? ''}',
  avatarAsset: '${isi['avatar_asset'] ?? 'assets/img/profil.jpg'}',
  avatarUrl: ApiConfig.urlFotoProfil('${isi['avatar_url'] ?? ''}'),
);

class AuthStateScope extends InheritedNotifier<AuthState> {
  const AuthStateScope({
    super.key,
    required AuthState state,
    required super.child,
  }) : super(notifier: state);

  static AuthState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthStateScope>();
    assert(scope != null, 'AuthStateScope tidak ditemukan pada context.');
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman tetap bisa dibuka tanpa scope
  /// (misalnya saat test atau preview).
  static AuthState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthStateScope>()?.notifier;
}
