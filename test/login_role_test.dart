// Pengujian login terpadu untuk User, Driver, dan Admin.
//
// Yang diuji di sini:
//  1. Satu form login melayani ketiga role.
//  2. Role dibaca dari backend, lalu mengarahkan ke shell yang benar.
//  3. Role tidak dikenal tidak mendapat akses apa pun.
//  4. Halaman internal tidak bisa dibuka tanpa sesi yang sesuai.
//  5. Tombol Register tetap berfungsi dan tidak menawarkan pilihan role.
//  6. Tombol "Masuk sebagai Admin" sudah tidak ada.
//  7. Tampilan login rapi di berbagai ukuran layar.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/main.dart';
import 'package:flutter_application_plnmobile/models/user_role.dart';
import 'package:flutter_application_plnmobile/pages/app_shell_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_shell_page.dart';
import 'package:flutter_application_plnmobile/pages/login_page.dart';
import 'package:flutter_application_plnmobile/pages/register_page.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_navigation.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/services/sesi_login_store.dart';
import 'package:flutter_application_plnmobile/state/admin_auth_state.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';
import 'package:flutter_application_plnmobile/widgets/session_guard.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_data_services.dart';

/// Service yang selalu mengembalikan role yang tidak dikenal (`'9'`).
///
/// Meniru akun yang role-nya rusak atau belum terdaftar di database.
class _RoleTidakDikenalService extends ApiAuthService {
  @override
  Future<DataResult<LoginResult>> loginUser({
    required String user,
    required String password,
  }) async => const DataResult.success(
    LoginResult(
      kdUser: 'USR009',
      nama: 'Akuan Rusak',
      role: '9',
      isAdmin: false,
    ),
  );

  @override
  Future<DataResult<LoginResult>> loginAdmin({
    required String user,
    required String password,
  }) async => loginUser(user: user, password: password);
}

/// Service yang selalu gagal, untuk menguji pesan error.
class _GagalService extends ApiAuthService {
  @override
  Future<DataResult<LoginResult>> loginUser({
    required String user,
    required String password,
  }) async => const DataResult.error(fakeUserError);

  @override
  Future<DataResult<LoginResult>> loginAdmin({
    required String user,
    required String password,
  }) async => const DataResult.error(fakeAdminError);
}

/// Menjalankan alur nyata: app -> onboarding -> layar login.
Future<void> _bukaLogin(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(const MyApp());
  await tester.tap(find.byType(OnboardingFirstPage));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
  await tester.pumpAndSettle();

  expect(find.byType(LoginPage), findsOneWidget);
}

/// Mengisi form login dan menekan tombol Login.
Future<void> _submitLogin(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);
  tearDownAll(() => ApiAuthService.testFactory = null);

  setUp(() => ApiAuthService.testFactory = FakeAuthService.new);

  // Penyimpanan sesi dipalsukan; plugin shared_preferences tidak terpasang
  // di widget test.
  setUp(() => SesiLoginStore.untukTest = SesiLoginPalsu());
  tearDown(() => SesiLoginStore.untukTest = null);

  group('Pembacaan role dari database', () {
    test('kode role dipetakan ke enum yang tepat', () {
      expect(UserRoleCode.dariKode('1'), UserRole.admin);
      expect(UserRoleCode.dariKode('2'), UserRole.user);
      expect(UserRoleCode.dariKode('3'), UserRole.driver);
    });

    test('kode kosong atau asing tidak dianggap sebagai role mana pun', () {
      expect(UserRoleCode.dariKode(null), isNull);
      expect(UserRoleCode.dariKode(''), isNull);
      expect(UserRoleCode.dariKode('  '), isNull);
      expect(UserRoleCode.dariKode('9'), isNull);
      expect(UserRoleCode.dariKode('admin'), isNull);

      // Penting: role asing tidak boleh jatuh ke User.
      expect(UserRoleCode.dariKode('9'), isNot(UserRole.user));
      expect(UserRoleCode.dariKode('9'), isNot(UserRole.admin));
      expect(UserRoleCode.dariKode('9'), isNot(UserRole.driver));
    });

    test('LoginResult menurunkan role dari kode yang dikirim backend', () {
      const admin = LoginResult(
        kdUser: 'USR001',
        nama: 'Admin',
        role: '1',
        isAdmin: true,
      );
      const driver = LoginResult(
        kdUser: 'DRV001',
        nama: 'Joko',
        role: '3',
        isAdmin: false,
      );
      const rusak = LoginResult(
        kdUser: 'USR009',
        nama: 'Rusak',
        role: '9',
        isAdmin: false,
      );

      expect(admin.userRole, UserRole.admin);
      expect(driver.userRole, UserRole.driver);
      expect(driver.isDriver, isTrue);
      expect(rusak.userRole, isNull);
    });
  });

  group('Pengalihan halaman berdasarkan role', () {
    testWidgets('User masuk ke Beranda User', (WidgetTester tester) async {
      await _bukaLogin(tester);
      await _submitLogin(tester, email: fakeUser, password: fakeUserPassword);

      expect(find.byType(AppShellPage), findsOneWidget);
      expect(find.byType(DriverShellPage), findsNothing);
      expect(find.byType(AdminShellPage), findsNothing);
    });

    testWidgets('Driver masuk ke Beranda Driver', (WidgetTester tester) async {
      await _bukaLogin(tester);
      await _submitLogin(
        tester,
        email: fakeDriver,
        password: fakeDriverPassword,
      );

      expect(find.byType(DriverShellPage), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(AdminShellPage), findsNothing);
    });

    testWidgets('Admin masuk ke Dashboard Admin', (WidgetTester tester) async {
      await _bukaLogin(tester);
      await _submitLogin(tester, email: fakeAdmin, password: fakeAdminPassword);

      expect(find.byType(AdminShellPage), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(DriverShellPage), findsNothing);
    });

    testWidgets('role tidak dikenal ditolak dan tidak membuka halaman', (
      WidgetTester tester,
    ) async {
      ApiAuthService.testFactory = _RoleTidakDikenalService.new;

      await _bukaLogin(tester);
      await _submitLogin(tester, email: 'apapun', password: 'apapun');

      // Pesan jelas untuk pengguna.
      expect(find.text(UserRoleCode.pesanRoleTidakDikenal), findsOneWidget);

      // Tidak ada shell role apa pun yang terbuka.
      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(DriverShellPage), findsNothing);
      expect(find.byType(AdminShellPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });
  });

  group('Penolakan login', () {
    testWidgets('password salah menampilkan pesan error', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);
      await _submitLogin(tester, email: fakeUser, password: 'password-salah');

      expect(find.text(fakeUserError), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(AdminShellPage), findsNothing);
      // Form login tetap terbuka supaya bisa mencoba lagi.
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('email kosong tidak memanggil backend', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(find.text('Password wajib diisi'), findsOneWidget);
    });

    testWidgets('service yang selalu gagal menampilkan pesan server', (
      WidgetTester tester,
    ) async {
      ApiAuthService.testFactory = _GagalService.new;

      await _bukaLogin(tester);
      await _submitLogin(tester, email: fakeUser, password: fakeUserPassword);

      expect(find.text(fakeUserError), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
    });
  });

  group('Perlindungan halaman internal', () {
    testWidgets('Dashboard Admin menolak sesi yang bukan Admin', (
      WidgetTester tester,
    ) async {
      // Akun User sudah login pada AuthState, tapi sesi Admin kosong.
      final AuthState auth = AuthState()..signIn();

      await tester.pumpWidget(
        AdminAuthStateScope(
          state: AdminAuthState(),
          child: AuthStateScope(
            state: auth,
            child: const MaterialApp(home: AdminShellPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminShellPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('Dashboard Admin menolak sesi kosong', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        AdminAuthStateScope(
          state: AdminAuthState(),
          child: const MaterialApp(home: AdminShellPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminShellPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('Beranda User menolak sesi Driver', (
      WidgetTester tester,
    ) async {
      final AuthState auth = AuthState()..signIn(role: UserRole.driver);

      await tester.pumpWidget(
        AuthStateScope(
          state: auth,
          child: const MaterialApp(home: AppShellPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('Beranda Driver menolak sesi User', (
      WidgetTester tester,
    ) async {
      final AuthState auth = AuthState()..signIn();

      await tester.pumpWidget(
        NotificationStateScope(
          state: NotificationState(),
          child: AuthStateScope(
            state: auth,
            child: const MaterialApp(home: DriverShellPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DriverShellPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('Penjaga tidak memblokir halaman saat sesi sesuai', (
      WidgetTester tester,
    ) async {
      final AuthState auth = AuthState()..signIn();

      await tester.pumpWidget(
        LoanStateScope(
          state: LoanState(),
          child: NotificationStateScope(
            state: NotificationState(),
            child: AuthStateScope(
              state: auth,
              child: MaterialApp(
                home: SessionGuard(
                  role: UserRole.user,
                  boleh: () => auth.isUser,
                  child: const AppShellPage(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppShellPage), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
    });
  });

  group('Sesi dan logout', () {
    test('sesi yang disimpan mengikuti role hasil login', () async {
      final AuthState auth = AuthState(authService: FakeAuthService());

      expect(await auth.signInWithApi(fakeUser, fakeUserPassword), isNull);
      expect(auth.userRole, UserRole.user);
      expect(auth.isUser, isTrue);

      // Sesi ditulis sebagai 'user'.
      expect(SesiLoginStore.untukTest!.isi!['tipe'], 'user');

      final AuthState driver = AuthState(authService: FakeAuthService());
      expect(
        await driver.signInWithApi(fakeDriver, fakeDriverPassword),
        isNull,
      );
      expect(driver.userRole, UserRole.driver);
      expect(driver.isDriver, isTrue);
      expect(SesiLoginStore.untukTest!.isi!['tipe'], 'driver');

      final AuthState admin = AuthState(authService: FakeAuthService());
      expect(await admin.signInWithApi(fakeAdmin, fakeAdminPassword), isNull);
      expect(admin.userRole, UserRole.admin);
      expect(admin.isAdmin, isTrue);
      // Admin disimpan sebagai 'admin' supaya layar awal memulihkannya ke
      // sesi Admin, bukan ke shell user.
      expect(SesiLoginStore.untukTest!.isi!['tipe'], 'admin');
    });

    test('role tidak dikenal tidak membuat sesi', () async {
      final AuthState auth = AuthState(authService: _RoleTidakDikenalService());

      final String? error = await auth.signInWithApi('apapun', 'apapun');

      expect(error, UserRoleCode.pesanRoleTidakDikenal);
      expect(auth.isSignedIn, isFalse);
      expect(auth.userRole, isNull);
    });

    testWidgets('User bisa logout dan kembali ke Login', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);
      await _submitLogin(tester, email: fakeUser, password: fakeUserPassword);
      expect(find.byType(AppShellPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('app_bottom_nav_profil')));
      await tester.pumpAndSettle();

      final keluar = find.widgetWithText(ElevatedButton, 'Keluar');
      await tester.ensureVisible(keluar);
      await tester.pumpAndSettle();
      await tester.tap(keluar);
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
    });
  });

  group('Tampilan halaman login', () {
    testWidgets('tombol "Masuk sebagai Admin" sudah tidak ada', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);

      expect(find.text('Masuk sebagai Admin'), findsNothing);
    });

    testWidgets('bagian wajib halaman login tetap ada', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);

      expect(find.text('PT PLN (Persero)'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.byTooltip('Tampilkan password'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Login'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Register'), findsOneWidget);
      expect(
        find.textContaining('Register Now', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('ikon password menampilkan lalu menyembunyikan password', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);

      await tester.enterText(find.byType(TextFormField).at(1), 'rahasia');
      await tester.pumpAndSettle();

      // Awalnya password tersembunyi, jadi tombolnya berarti "tampilkan".
      expect(find.byTooltip('Tampilkan password'), findsOneWidget);
      await tester.tap(find.byTooltip('Tampilkan password'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Sembunyikan password'), findsOneWidget);
    });

    testWidgets('Register membuka halaman pendaftaran', (
      WidgetTester tester,
    ) async {
      await _bukaLogin(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Register'));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.text('Masuk sebagai Admin'), findsNothing);
    });

    testWidgets('tampilan rapi tanpa overflow di berbagai ukuran', (
      WidgetTester tester,
    ) async {
      for (final size in <Size>[
        const Size(320, 640),
        const Size(393, 852),
        const Size(412, 915),
      ]) {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await _bukaLogin(tester);

        expect(
          tester.takeException(),
          isNull,
          reason: 'tidak boleh overflow di $size',
        );
        expect(find.byType(LoginPage), findsOneWidget);
      }
    });
  });
}
