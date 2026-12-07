import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';

/// Kredensial yang dipakai test, sama dengan konstanta di `login_page.dart`.
const String fakeUser = 'admin@pln.co.id';
const String fakeUserPassword = '12345678';
const String fakeAdmin = 'admin2@pln.co.id';
const String fakeAdminPassword = '12345678';

/// Kredensial Driver, dipakai menguji pengalihan halaman berbasis role.
const String fakeDriver = 'driver@pln.co.id';
const String fakeDriverPassword = '12345678';

/// Pesan error yang harus sama dengan yang muncul di UI.
const String fakeUserError = 'Email atau password salah.';
const String fakeAdminError = 'Email atau password Admin salah.';

/// Pengganti [ApiAuthService] untuk widget test.
///
/// Widget test memakai `TestWidgetsFlutterBinding`, yang membuat setiap
/// request HTTP otomatis gagal (status 400) tanpa benar-benar menghubungi
/// server. Karena itu halaman login tidak bisa memanggil server sungguhan
/// tanpa membuat test yang lain gagal.
///
/// Class ini meniru perilaku backend: kredensial yang cocok berhasil, selain
/// itu ditolak dengan pesan yang sama seperti di aplikasi.
class FakeAuthService extends ApiAuthService {
  FakeAuthService({
    this.user = fakeUser,
    this.password = fakeUserPassword,
    this.admin = fakeAdmin,
    this.adminPassword = fakeAdminPassword,
    this.driver = fakeDriver,
    this.driverPassword = fakeDriverPassword,
  });

  final String user;
  final String password;
  final String admin;
  final String adminPassword;
  final String driver;
  final String driverPassword;

  static const LoginResult _userResult = LoginResult(
    kdUser: 'USR002',
    nama: 'Andi Pratama',
    role: '2',
    isAdmin: false,
    email: 'andi.pratama@pln.co.id',
    noTelp: '0881 2345 6789',
    unitKerja: 'UP3 Magelang',
    nip: '1908125456709010',
    statusUser: 'A',
  );

  static const LoginResult _adminResult = LoginResult(
    kdUser: 'USR001',
    nama: 'Admin',
    role: '1',
    isAdmin: true,
    email: 'admin@pln.co.id',
    noTelp: '0881 2345 6789',
    unitKerja: 'UP3 Magelang',
    statusUser: 'A',
  );

  static const LoginResult _driverResult = LoginResult(
    kdUser: 'DRV001',
    kdDriver: 'A001',
    nama: 'Joko',
    role: '3',
    isAdmin: false,
    noTelp: '089888009889',
    unitKerja: 'Driver UP3 Magelang',
    statusUser: 'A',
  );

  @override
  Future<DataResult<LoginResult>> loginUser({
    required String user,
    required String password,
  }) async {
    // Backend `login.php` tidak membatasi role: satu form login melayani
    // User, Driver, dan Admin, lalu role diambil dari akun yang tersimpan.
    // Fake ini meniru perilaku itu, bukan flow per-role terpisah.
    if (this.user == user && this.password == password) {
      return const DataResult.success(_userResult);
    }
    if (admin == user && adminPassword == password) {
      return const DataResult.success(_adminResult);
    }
    if (driver == user && driverPassword == password) {
      return const DataResult.success(_driverResult);
    }
    return const DataResult.error(fakeUserError);
  }

  @override
  Future<DataResult<LoginResult>> loginAdmin({
    required String user,
    required String password,
  }) async => (admin == user && adminPassword == password)
      ? const DataResult.success(_adminResult)
      : const DataResult.error(fakeAdminError);

  @override
  Future<DataResult<Map<String, dynamic>>> registerUser({
    required String username,
    required String email,
    required String password,
  }) async =>
      const DataResult.success(<String, dynamic>{'status': 'ok'});
}
