import '../models/admin_profile.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../utils/api_config.dart';
import 'api_client.dart';
import 'data_result.dart';

/// Hasil login yang dikembalikan [ApiAuthService].
///
/// [isAdmin] menentukan halaman mana yang dibuka setelah login berhasil.
class LoginResult {
  const LoginResult({
    required this.kdUser,
    required this.nama,
    required this.role,
    required this.isAdmin,
    this.email,
    this.noTelp,
    this.unitKerja,
    this.nip,
    this.statusUser,
    this.foto,
    this.kdDriver,
  });

  final String kdUser;
  final String nama;
  final String role;
  final bool isAdmin;
  final String? email;
  final String? noTelp;
  final String? unitKerja;
  final String? nip;
  final String? statusUser;

  /// Kode driver dari `dt_driver` (`A001`), hanya diisi untuk akun Driver.
  ///
  /// Backend tidak wajib mengirim kolom ini: kalau kosong, akun Driver tetap
  /// bisa login dan membuka notifikasi miliknya sendiri.
  final String? kdDriver;

  /// URL foto profil dari server; null/kosong kalau belum ada foto.
  final String? foto;

  /// True kalau akun ini adalah Driver (`role = '3'`).
  ///
  /// Role dibaca apa adanya dari backend, jadi menambah role baru tidak
  /// perlu mengubah `login.php`, cukup dibaca di aplikasi ini.
  bool get isDriver => role == '3';

  /// Peran akun sesuai kode role dari database.
  ///
  /// Null kalau kodenya kosong atau tidak dikenal — lihat
  /// [UserRoleCode.dariKode].
  UserRole? get userRole => UserRoleCode.dariKode(role);

  /// Mengubah data login menjadi [UserProfile] untuk halaman user biasa.
  ///
  /// Kolom database yang NULL diganti teks kosong supaya model ini yang
  /// selalu berisi String tidak-null tidak ikut bermasalah.
  ///
  /// Catatan: `dt_user` tidak punya kolom "jabatan", jadi label peran
  /// dibuat dari kolom `role` agar tampilan halaman tetap sama.
  UserProfile toUserProfile() => UserProfile(
    name: nama,
    status: isAdmin ? 'Administrator' : 'Pegawai',
    nip: nip ?? '',
    unit: unitKerja ?? '',
    phone: noTelp ?? '',
    email: email ?? '',
    avatarUrl: ApiConfig.urlFotoProfil(foto ?? ''),
  );

  /// Mengubah data login menjadi [AdminProfile] untuk halaman admin.
  AdminProfile toAdminProfile() => AdminProfile(
    name: nama,
    role: isAdmin ? 'Administrator' : 'Admin',
    phone: noTelp ?? '',
    email: email ?? '',
    avatarUrl: ApiConfig.urlFotoProfil(foto ?? ''),
  );
}

/// Service login yang memakai backend PHP di XAMPP.
///
/// Mengembalikan [DataResult] supaya pemanggilnya tidak perlu tahu
/// detail HTTP maupun bentuk JSON-nya.
class ApiAuthService {
  ApiAuthService({ApiClient? client}) : _client = client ?? ApiClient();

  /// Hanya untuk widget test: kalau diisi, semua service yang dibuat tanpa
  /// parameter memakai instance dari factory ini.
  ///
  /// Widget test memakai `TestWidgetsFlutterBinding`, yang otomatis
  /// menggagalkan setiap request HTTP. Tanpa titik ini, halaman login akan
  /// selalu gagal dan seluruh test navigasi ikut gagal.
  static ApiAuthService Function()? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static ApiAuthService create() => testFactory?.call() ?? ApiAuthService();

  final ApiClient _client;

  /// Login user biasa.
  ///
  /// Backend menolak dengan [ApiException] bila kredensial salah, jadi
  /// error-nya diteruskan apa adanya ke [DataResult.error].
  Future<DataResult<LoginResult>> loginUser({
    required String user,
    required String password,
  }) => _login(user: user, password: password, expectAdmin: false);

  /// Login admin. Sama seperti [loginUser], tapi backend dikunci agar hanya
  /// `role = '1'` yang diterima.
  Future<DataResult<LoginResult>> loginAdmin({
    required String user,
    required String password,
  }) => _login(user: user, password: password, expectAdmin: true);

  /// Registrasi akun baru peminjam.
  Future<DataResult<Map<String, dynamic>>> registerUser({
    required String username,
    required String email,
    required String password,
  }) async {
    if (username.trim().isEmpty) {
      return const DataResult.error('Username wajib diisi.');
    }
    if (email.trim().isEmpty) {
      return const DataResult.error('Email wajib diisi.');
    }
    if (password.isEmpty) {
      return const DataResult.error('Password wajib diisi.');
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        'register.php',
        body: {
          'username': username.trim(),
          'email': email.trim(),
          'password': password,
        },
      );

      if (body['success'] != true) {
        final message = body['message'];
        return DataResult.error(
          message is String && message.isNotEmpty
              ? message
              : 'Registrasi gagal.',
        );
      }

      final data = body['data'];
      return DataResult.success(
        data is Map<String, dynamic> ? data : <String, dynamic>{},
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  Future<DataResult<LoginResult>> _login({
    required String user,
    required String password,
    required bool expectAdmin,
  }) async {
    if (user.trim().isEmpty || password.isEmpty) {
      return const DataResult.error('Username dan password wajib diisi.');
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        'login.php',
        body: {'user': user.trim(), 'password': password},
      );

      if (body['success'] != true) {
        final message = body['message'];
        return DataResult.error(
          message is String && message.isNotEmpty ? message : 'Login gagal.',
        );
      }

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        return const DataResult.error('Data login tidak lengkap.');
      }

      final role = '${data['role'] ?? ''}';
      final isAdmin = role == '1';

      // Role harus salah satu yang dikenal aplikasi. Akun dengan kode role
      // lain tidak boleh mendapat sesi sama sekali, supaya tidak pernah
      // mendarat di halaman role yang keliru.
      if (UserRoleCode.dariKode(role) == null) {
        return const DataResult.error(UserRoleCode.pesanRoleTidakDikenal);
      }

      // Menjaga agar user biasa tidak bisa masuk lewat halaman Admin,
      // dan sebaliknya. Pemeriksaan ditegakkan di backend juga.
      if (expectAdmin && !isAdmin) {
        return const DataResult.error('Akun ini bukan akun Admin.');
      }

      return DataResult.success(
        LoginResult(
          kdUser: '${data['kd_user'] ?? ''}',
          nama: '${data['nama'] ?? ''}',
          role: role,
          isAdmin: isAdmin,
          email: data['email'] as String?,
          noTelp: data['no_telp'] as String?,
          unitKerja: data['unit_kerja'] as String?,
          nip: data['nip'] as String?,
          statusUser: data['status_user'] as String?,
          foto: data['foto'] as String?,
          // Backend boleh belum mengirim kolom ini untuk role lama.
          kdDriver: data['kd_driver'] as String?,
        ),
      );
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }
}
