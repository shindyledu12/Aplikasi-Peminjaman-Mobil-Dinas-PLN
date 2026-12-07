import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/main.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_navigation.dart';
import 'package:flutter_application_plnmobile/pages/app_shell_page.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/sesi_login_store.dart';
import 'package:flutter_application_plnmobile/state/admin_auth_state.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_data_services.dart';

void main() {
  // Widget test tidak boleh memanggil HTTP sungguhan, jadi login memakai fake.
  setUpAll(() => ApiAuthService.testFactory = FakeAuthService.new);
  setUpAll(useFakeDataServices);
  tearDownAll(useRealDataServices);
  tearDownAll(() => ApiAuthService.testFactory = null);

  // Penyimpanan sesi dipalsukan; plugin shared_preferences tidak terpasang
  // di widget test.
  setUp(() => SesiLoginStore.untukTest = SesiLoginPalsu());
  tearDown(() => SesiLoginStore.untukTest = null);

  /// Isi sesi user yang sudah login, sama bentuknya dengan yang disimpan
  /// `AuthState._isiSesi()` lewat login.
  Map<String, dynamic> sesiUser() => <String, dynamic>{
    'tipe': 'user',
    'kd_user': 'USR002',
    'role': '2',
    'profil': <String, dynamic>{
      'name': 'Andi Pratama',
      'status': 'Pegawai',
      'nip': '1908125456709010',
      'unit': 'UP3 Magelang',
      'phone': '0881 2345 6789',
      'email': 'andi.pratama@pln.co.id',
      'avatar_asset': 'assets/img/profil.jpg',
      'avatar_url': '',
    },
  };

  /// Isi sesi Admin, sama bentuknya dengan yang disimpan
  /// `AdminAuthState._isiSesi()` lewat login.
  Map<String, dynamic> sesiAdmin() => <String, dynamic>{
    'tipe': 'admin',
    'kd_user': 'USR001',
    'role': '1',
    'profil': <String, dynamic>{
      'name': 'Admin',
      'role': 'Administrator',
      'phone': '0881 2345 6789',
      'email': 'admin@pln.co.id',
      'avatar_asset': 'assets/img/profil.jpg',
    },
  };

  group('reload tidak mengeluarkan pengguna', () {
    testWidgets('sesi user tersimpan: aplikasi langsung masuk ke shell', (
      tester,
    ) async {
      SesiLoginStore.untukTest!.isi = sesiUser();

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingFirstPage), findsNothing);
      expect(find.byType(AppShellPage), findsOneWidget);
    });

    testWidgets(
      'sesi Admin tersimpan: aplikasi langsung masuk ke shell Admin',
      (tester) async {
        SesiLoginStore.untukTest!.isi = sesiAdmin();

        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingFirstPage), findsNothing);
        expect(find.byType(AdminShellPage), findsOneWidget);
      },
    );

    testWidgets('tanpa sesi (sudah keluar): tetap di layar onboarding', (
      tester,
    ) async {
      SesiLoginStore.untukTest!.isi = null;

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingFirstPage), findsOneWidget);
      expect(find.byType(AppShellPage), findsNothing);
      expect(find.byType(AdminShellPage), findsNothing);
    });
  });

  group('sesi disimpan oleh login dan dihapus oleh tombol Keluar', () {
    test('login user menyimpan sesi, signOut menghapusnya', () async {
      final AuthState state = AuthState();

      final String? error = await state.signInWithApi(
        fakeUser,
        fakeUserPassword,
      );

      expect(error, isNull);
      expect(state.isSignedIn, isTrue);
      expect(SesiLoginStore.untukTest!.isi?['tipe'], 'user');
      expect(SesiLoginStore.untukTest!.isi?['kd_user'], 'USR002');

      state.signOut();

      expect(state.isSignedIn, isFalse);
      expect(SesiLoginStore.untukTest!.isi, isNull);
    });

    test('login Admin menyimpan sesi dengan tipe admin', () async {
      final AdminAuthState state = AdminAuthState();

      final String? error = await state.signInWithApi(
        fakeAdmin,
        fakeAdminPassword,
      );

      expect(error, isNull);
      expect(state.isSignedIn, isTrue);
      expect(SesiLoginStore.untukTest!.isi?['tipe'], 'admin');

      state.signOut();

      expect(SesiLoginStore.untukTest!.isi, isNull);
    });

    test('pulihkanSesi mengembalikan profil dari sesi tersimpan', () {
      final AuthState state = AuthState();
      state.pulihkanSesi(sesiUser());

      expect(state.isSignedIn, isTrue);
      expect(state.kdUser, 'USR002');
      expect(state.role, '2');
      expect(state.user?.name, 'Andi Pratama');
      expect(state.user?.nip, '1908125456709010');

      final AdminAuthState admin = AdminAuthState();
      admin.pulihkanSesi(sesiAdmin());

      expect(admin.isSignedIn, isTrue);
      expect(admin.kdUser, 'USR001');
      expect(admin.profile?.name, 'Admin');
      expect(admin.profile?.role, 'Administrator');
    });
  });
}
