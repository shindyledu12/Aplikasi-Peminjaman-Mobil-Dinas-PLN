// Pengujian unggah foto profil dari halaman Profil (rol user).
//
// 1. Alur dari halaman: tap avatar -> pilih galeri/kamera -> foto dibaca
//    sebagai byte (aman di web) -> diperiksa -> diunggah -> avatar berganti
//    ke foto server dan SnackBar sukses muncul.
// 2. Foto yang isinya bukan gambar ditolak sebelum sempat dikirim.
// 3. Membatalkan pilihan tidak mengunggah apa pun.
// 4. Halaman Data Diri ikut menampilkan foto profil yang sama.
// 5. Jalur HTTP [ApiProfileService.uploadFoto]: multipart unggah + PUT
//    `profil.php`, ditolak tanpa session, dan gagal unggahan tidak
//    menyentuh profil.
//
// Byte-nya dibaca lewat `XFile.fromData` supaya pemeriksaan magic number
// tetap teruji tanpa IO nyata (baca berkas tidak pernah selesai di zona
// FakeAsync widget test).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/user_profile.dart';
import 'package:flutter_application_plnmobile/models/user_role.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_personal_data_page.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_profile_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_profile_page.dart';
import 'package:flutter_application_plnmobile/pages/personal_data_page.dart';
import 'package:flutter_application_plnmobile/pages/profile_page.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_profile_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/services/sesi_login_store.dart';
import 'package:flutter_application_plnmobile/state/admin_auth_state.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_data_services.dart';

/// PNG 1x1 transparan, isi foto uji paling ringan (lolos magic number).
const List<int> _pngSatuPixel = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

/// Membungkus halaman dengan scope state yang sama seperti aplikasi.
Widget _host(Widget child, {AuthState? auth}) {
  final authState = auth ?? (AuthState()..signIn());
  return AuthStateScope(
    state: authState,
    child: LoanStateScope(
      state: LoanState(),
      child: NotificationStateScope(
        state: NotificationState(),
        child: MaterialApp(home: child),
      ),
    ),
  );
}

Widget _hostAdmin(Widget child, {AdminAuthState? admin, AuthState? auth}) {
  final adminState = admin ?? (AdminAuthState()..signIn());
  final authState = auth ?? (AuthState()..signIn(role: UserRole.admin));
  return AuthStateScope(
    state: authState,
    child: AdminAuthStateScope(
      state: adminState,
      child: MaterialApp(home: child),
    ),
  );
}

Widget _hostDriver(Widget child, {AuthState? auth, DriverTaskState? driverTask}) {
  final authState = auth ?? (AuthState()..signIn(role: UserRole.driver));
  final taskState = driverTask ?? DriverTaskState();
  return AuthStateScope(
    state: authState,
    child: DriverTaskStateScope(
      state: taskState,
      child: MaterialApp(home: child),
    ),
  );
}

/// Avatar yang memakai foto server (bukan gambar bawaan).
Finder fotoServer() => find.byWidgetPredicate(
  (widget) => widget is Image && widget.image is NetworkImage,
);

void main() {
  group('halaman Profil — unggah foto profil', () {
    late _FakeImagePicker picker;

    setUp(() {
      useFakeDataServices();
      resetFakeFotoProfil();

      picker = _FakeImagePicker([
        XFile.fromData(
          Uint8List.fromList(_pngSatuPixel),
          name: 'IMG_9999.heic',
          path: 'IMG_9999.heic',
        ),
      ]);
      ImagePickerPlatform.instance = picker;
    });

    tearDown(() {
      ImagePickerPlatform.instance = _RestoreImagePicker();
      useRealDataServices();
    });

    /// Menekan avatar lalu memilih "Pilih dari Galeri" pada sheet sumber.
    Future<void> pilihDariGaleri(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();
    }

    /// SnackBar menyisakan timer; diakhiri dengan pump supaya habis.
    Future<void> bersihkanSnackBar(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('foto dari galeri diunggah lalu avatar memakai foto server', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const ProfilePage()));
      await tester.pumpAndSettle();

      // Sebelum unggah: masih gambar bawaan, nama user tampil.
      expect(fotoServer(), findsNothing);
      expect(find.text('Andi Pratama'), findsOneWidget);

      await pilihDariGaleri(tester);

      expect(picker.callCount, 1, reason: 'galeri dibuka sekali');
      expect(
        fakeFotoProfilPanggilan,
        1,
        reason: 'foto dikirim ke service tepat satu kali',
      );
      expect(
        fakeFotoProfilBytes,
        _pngSatuPixel,
        reason: 'isi byte dikirim apa adanya, bukan path berkas',
      );
      expect(
        fakeFotoProfilNamaFile,
        'IMG_9999.png',
        reason: 'nama berkas mengikuti isi (.png), bukan ekstensi .heic',
      );

      // Sesudah unggah: avatar memakai foto server + konfirmasi sukses.
      expect(fotoServer(), findsOneWidget);
      expect(find.text('Foto profil berhasil diperbarui.'), findsOneWidget);
      // Profil lain tidak ikut berubah.
      expect(find.text('Andi Pratama'), findsOneWidget);

      await bersihkanSnackBar(tester);
    });

    testWidgets('isi berkas bukan gambar ditolak tanpa unggahan', (
      tester,
    ) async {
      picker.files = [
        XFile.fromData(
          Uint8List.fromList(utf8.encode('bukan gambar')),
          name: 'catatan.txt',
          path: 'catatan.txt',
        ),
      ];

      await tester.pumpWidget(_host(const ProfilePage()));
      await tester.pumpAndSettle();

      await pilihDariGaleri(tester);

      expect(
        fakeFotoProfilPanggilan,
        0,
        reason: 'foto tidak lolos pemeriksaan, jadi tidak boleh dikirim',
      );
      expect(find.textContaining('Format foto'), findsOneWidget);
      expect(fotoServer(), findsNothing, reason: 'avatar tidak berubah');

      await bersihkanSnackBar(tester);
    });

    testWidgets('membatalkan pilihan foto tidak mengunggah apa pun', (
      tester,
    ) async {
      picker.files = <XFile>[]; // pickImage mengembalikan null

      await tester.pumpWidget(_host(const ProfilePage()));
      await tester.pumpAndSettle();

      await pilihDariGaleri(tester);

      expect(picker.callCount, 1);
      expect(fakeFotoProfilPanggilan, 0);
      expect(find.byType(SnackBar), findsNothing);
      expect(fotoServer(), findsNothing);
    });

    testWidgets('di desktop, tombol kamera diganti keterangan', (tester) async {
      // Meniru Chrome di Windows/macOS/Linux: di sana kamera tidak bisa
      // dibuka, jadi "Ambil Foto" harus diganti keterangan, bukan membuka
      // dialog berkas yang dikira kamera.
      //
      // Override-nya di-reset di finally karena framework memeriksa
      // variabel debug foundation tepat setelah badan tes selesai, sebelum
      // addTearDown sempat berjalan.
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(_host(const ProfilePage()));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.photo_camera_outlined));
        await tester.pumpAndSettle();

        expect(
          find.text('Ambil Foto'),
          findsNothing,
          reason: 'desktop tidak punya kamera yang bisa dibuka',
        );
        expect(
          find.text('Kamera tidak tersedia di browser desktop'),
          findsOneWidget,
        );
        expect(find.text('Pilih foto dari galeri.'), findsOneWidget);
        expect(find.text('Pilih dari Galeri'), findsOneWidget);

        await tester.tap(find.text('Pilih dari Galeri'));
        await tester.pumpAndSettle();

        expect(picker.sumberTerakhir, ImageSource.gallery);
        expect(
          fakeFotoProfilPanggilan,
          1,
          reason: 'alur unggah galeri tetap berjalan seperti biasa',
        );

        await bersihkanSnackBar(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('halaman Data Diri menampilkan foto profil dari server', (
      tester,
    ) async {
      const UserProfile user = UserProfile(
        name: 'Andi Pratama',
        status: 'Pegawai',
        nip: '1908125456709010',
        unit: 'UP3 Magelang',
        phone: '0881 2345 6789',
        email: 'andi.pratama@pln.co.id',
        avatarUrl:
            'http://localhost/flutterpln_api/uploads/bukti_profil_test.png',
      );

      await tester.pumpWidget(_host(PersonalDataPage(user: user)));
      await tester.pumpAndSettle();

      expect(fotoServer(), findsOneWidget);
      expect(
        find.text('Andi Pratama'),
        findsAtLeastNWidgets(1),
        reason: 'nama tampil di kartu foto dan pada kolom data',
      );
    });
  });

  group('unggahan foto profil ke server', () {
    late List<http.Request> permintaan;
    late MockClient klien;

    const String urlFoto =
        'http://localhost/flutterpln_api/uploads/'
        'bukti_20261013023104_a38cc113.jpg';

    setUp(() {
      permintaan = <http.Request>[];

      klien = MockClient((request) async {
        permintaan.add(request);

        // Unggahan berkas (multipart).
        if (request.url.path.endsWith('/upload.php')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'message': 'Bukti berhasil diunggah.',
              'nama_file': 'bukti_20261013023104_a38cc113.jpg',
              'nama_asli': 'IMG_9999.png',
              'ukuran': _pngSatuPixel.length,
              'url': urlFoto,
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }

        // Penyimpanan nama berkas ke dt_user.foto.
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': true,
            'message': 'Data diri berhasil diperbarui.',
            'data': <String, Object?>{
              'kd_user': 'USR002',
              'nama': 'Budi Santoso',
              'email': 'budi@gmail.com',
              'no_telp': '087999999999',
              'unit_kerja': 'keuangan',
              'nip': '8976445765',
              'role': '2',
              'jabatan': 'Pegawai',
              'status_user': 'A',
              'foto': urlFoto,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
    });

    ApiProfileService service({String kdUser = 'USR002'}) => ApiProfileService(
      client: ApiClient(client: klien),
      kdUser: kdUser,
    );

    test('byte diunggah dulu, lalu nama berkas disimpan ke profil', () async {
      final DataResult<ProfileData> hasil = await service().uploadFoto(
        bytes: _pngSatuPixel,
        filename: 'IMG_9999.png',
      );

      expect(permintaan, hasLength(2), reason: 'unggah lalu simpan');

      final http.Request upload = permintaan.first;
      expect(upload.method, 'POST');
      expect(upload.url.path, endsWith('/upload.php'));
      expect(upload.headers['content-type'], startsWith('multipart/form-data'));

      final String isi = utf8.decode(upload.bodyBytes, allowMalformed: true);
      expect(isi, contains('name="file"'));
      expect(isi, contains('filename="IMG_9999.png"'));
      expect(isi, contains('name="kd_user"'));
      expect(isi, contains('USR002'));
      expect(isi, contains('name="jenis"'));
      expect(isi, contains('foto_profil'));

      final http.Request simpan = permintaan.last;
      expect(simpan.method, 'PUT');
      expect(simpan.url.path, endsWith('/profil.php'));
      expect(simpan.headers['content-type'], startsWith('application/json'));
      expect(simpan.body, contains('"kd_user":"USR002"'));
      expect(
        simpan.body,
        contains('"foto":"bukti_20261013023104_a38cc113.jpg"'),
        reason: 'yang disimpan nama berkasnya, bukan URL',
      );

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data!.foto, urlFoto);
      expect(hasil.data!.toUserProfile().avatarUrl, urlFoto);
    });

    test('tanpa session ditolak sebelum server dihubungi', () async {
      final DataResult<ProfileData> hasil = await service(
        kdUser: '',
      ).uploadFoto(bytes: _pngSatuPixel, filename: 'IMG_9999.png');

      expect(hasil.isSuccess, isFalse);
      expect(hasil.errorMessage, contains('login'));
      expect(permintaan, isEmpty, reason: 'tidak ada request keluar');
    });

    test('unggahan ditolak server: profil tidak disentuh', () async {
      final List<http.Request> keluar = <http.Request>[];
      final MockClient tolak = MockClient((request) async {
        keluar.add(request);
        return http.Response(
          jsonEncode(<String, Object?>{
            'success': false,
            'message': 'Format berkas harus jpg, jpeg, png, atau webp.',
          }),
          400,
          headers: {'content-type': 'application/json'},
        );
      });

      final DataResult<ProfileData> hasil = await ApiProfileService(
        client: ApiClient(client: tolak),
        kdUser: 'USR002',
      ).uploadFoto(bytes: _pngSatuPixel, filename: 'IMG_9999.heic');

      expect(hasil.isSuccess, isFalse);
      expect(hasil.errorMessage, contains('Format berkas'));
      expect(keluar, hasLength(1), reason: 'PUT profil tidak dijalankan');
      expect(keluar.single.url.path, endsWith('/upload.php'));
    });
  });

  group('login membawa foto profil', () {
    const String urlFoto =
        'http://localhost/flutterpln_api/uploads/'
        'bukti_20261013023104_a38cc113.jpg';

    /// Login palsu yang datanya meniru jawaban `login.php`.
    MockClient login({required Object? foto}) => MockClient(
      (request) async => http.Response(
        jsonEncode(<String, Object?>{
          'success': true,
          'message': 'Login berhasil',
          'data': <String, Object?>{
            'kd_user': 'USR002',
            'nama': 'Budi Santoso',
            'email': 'budi@gmail.com',
            'no_telp': '087999999999',
            'unit_kerja': 'keuangan',
            'nip': '8976445765',
            'role': '2',
            'role_label': 'User',
            'is_admin': false,
            'status_user': 'A',
            'foto': foto,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );

    test('foto dari login sampai ke UserProfile.avatarUrl', () async {
      final DataResult<LoginResult> hasil = await ApiAuthService(
        client: ApiClient(client: login(foto: urlFoto)),
      ).loginUser(user: 'budi', password: 'rahasia');

      expect(hasil.isSuccess, isTrue);
      expect(
        hasil.data!.toUserProfile().avatarUrl,
        urlFoto,
        reason: 'avatar langsung memakai foto server setelah login',
      );
    });

    test('tanpa foto di database avatar memakai gambar bawaan', () async {
      final DataResult<LoginResult> hasil = await ApiAuthService(
        client: ApiClient(client: login(foto: '')),
      ).loginUser(user: 'budi', password: 'rahasia');

      expect(hasil.isSuccess, isTrue);
      expect(hasil.data!.toUserProfile().avatarUrl, isEmpty);
      expect(
        hasil.data!.toUserProfile().avatarAsset,
        'assets/img/profil.jpg',
        reason: 'gambar bawaan tetap dipakai sebagai cadangan',
      );
    });
  });

  group('halaman Profil Driver — unggah foto profil', () {
    late _FakeImagePicker picker;

    setUp(() {
      useFakeDataServices();
      resetFakeFotoProfil();

      picker = _FakeImagePicker([
        XFile.fromData(
          Uint8List.fromList(_pngSatuPixel),
          name: 'driver_photo.png',
          path: 'driver_photo.png',
        ),
      ]);
      ImagePickerPlatform.instance = picker;
    });

    tearDown(() {
      ImagePickerPlatform.instance = _RestoreImagePicker();
      useRealDataServices();
    });

    testWidgets('foto dari galeri diunggah lalu avatar Driver memakai foto server', (
      tester,
    ) async {
      await tester.pumpWidget(_hostDriver(const DriverProfilePage()));
      await tester.pumpAndSettle();

      expect(fotoServer(), findsNothing);

      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(picker.callCount, 1);
      expect(fakeFotoProfilPanggilan, 1);
      expect(fotoServer(), findsOneWidget);
      expect(find.text('Foto profil berhasil diperbarui.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('membatalkan pilihan foto tidak mengubah avatar Driver', (
      tester,
    ) async {
      picker.files = <XFile>[];

      await tester.pumpWidget(_hostDriver(const DriverProfilePage()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(picker.callCount, 1);
      expect(fakeFotoProfilPanggilan, 0);
      expect(fotoServer(), findsNothing);
    });
  });

  group('halaman Profil Admin — unggah foto profil', () {
    late _FakeImagePicker picker;

    setUp(() {
      useFakeDataServices();
      resetFakeFotoProfil();

      picker = _FakeImagePicker([
        XFile.fromData(
          Uint8List.fromList(_pngSatuPixel),
          name: 'admin_photo.png',
          path: 'admin_photo.png',
        ),
      ]);
      ImagePickerPlatform.instance = picker;
    });

    tearDown(() {
      ImagePickerPlatform.instance = _RestoreImagePicker();
      useRealDataServices();
    });

    testWidgets('foto dari galeri diunggah lalu avatar Admin memakai foto server', (
      tester,
    ) async {
      await tester.pumpWidget(_hostAdmin(const AdminProfilePage()));
      await tester.pumpAndSettle();

      expect(fotoServer(), findsNothing);

      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(picker.callCount, 1);
      expect(fakeFotoProfilPanggilan, 1);
      expect(fotoServer(), findsOneWidget);
      expect(find.text('Foto profil berhasil diperbarui.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('halaman Data Diri Admin ikut menampilkan foto profil dari server', (
      tester,
    ) async {
      final AdminAuthState adminState = AdminAuthState()..signIn();
      await tester.pumpWidget(
        _hostAdmin(
          const AdminProfilePage(),
          admin: adminState,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(fotoServer(), findsOneWidget);

      await tester.pumpWidget(
        _hostAdmin(
          AdminPersonalDataPage(profile: adminState.profile!),
          admin: adminState,
        ),
      );
      await tester.pumpAndSettle();

      expect(fotoServer(), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('persistensi foto profil lintas logout dan login kembali untuk 3 role', () {
    setUp(() {
      SesiLoginStore.untukTest = SesiLoginPalsu();
    });

    tearDown(() {
      SesiLoginStore.untukTest = null;
    });

    test('User: foto profil tersimpan di sesi dan tetap ada saat login kembali', () async {
      final fakeAuth = FakeAuthService();
      final auth = AuthState(authService: fakeAuth);

      final err = await auth.signInWithApi(fakeUser, fakeUserPassword);
      expect(err, isNull);
      expect(auth.isSignedIn, isTrue);

      final updatedUser = auth.user!.copyWith(avatarUrl: 'http://localhost/flutterpln-main/server/uploads/user_test.png');
      auth.updateUser(updatedUser);

      expect(auth.user!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/user_test.png');
      expect(SesiLoginStore.untukTest!.isi?['profil']?['avatar_url'], 'http://localhost/flutterpln-main/server/uploads/user_test.png');

      auth.signOut();
      expect(auth.isSignedIn, isFalse);
      expect(SesiLoginStore.untukTest!.isi, isNull);

      final authServiceWithPhoto = ApiAuthService(
        client: ApiClient(
          client: MockClient((request) async {
            return http.Response(
              jsonEncode({
                'success': true,
                'message': 'Login berhasil.',
                'data': {
                  'kd_user': 'USR002',
                  'nama': 'Andi Pratama',
                  'user': 'budi',
                  'email': 'andi@pln.co.id',
                  'no_telp': '08123456789',
                  'unit_kerja': 'UP3 Magelang',
                  'nip': '123456',
                  'foto': 'http://localhost/flutterpln-main/server/uploads/user_test.png',
                  'role': '2',
                  'kd_driver': null,
                  'status_user': 'A',
                  'is_admin': false,
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );

      final reAuth = AuthState(authService: authServiceWithPhoto);
      final err2 = await reAuth.signInWithApi('budi', 'password');
      expect(err2, isNull);
      expect(reAuth.isSignedIn, isTrue);
      expect(reAuth.user!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/user_test.png');
    });

    test('Driver: foto profil tersimpan di sesi dan tetap ada saat login kembali', () async {
      final fakeAuth = FakeAuthService();
      final auth = AuthState(authService: fakeAuth);

      final err = await auth.signInWithApi(fakeDriver, fakeDriverPassword);
      expect(err, isNull);
      expect(auth.isDriver, isTrue);

      final updatedDriver = auth.user!.copyWith(avatarUrl: 'http://localhost/flutterpln-main/server/uploads/driver_test.png');
      auth.updateUser(updatedDriver);

      expect(auth.user!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/driver_test.png');
      expect(SesiLoginStore.untukTest!.isi?['profil']?['avatar_url'], 'http://localhost/flutterpln-main/server/uploads/driver_test.png');

      auth.signOut();
      expect(auth.isSignedIn, isFalse);

      final authServiceWithPhoto = ApiAuthService(
        client: ApiClient(
          client: MockClient((request) async {
            return http.Response(
              jsonEncode({
                'success': true,
                'message': 'Login berhasil.',
                'data': {
                  'kd_user': 'DRV001',
                  'nama': 'Joko',
                  'user': 'joko',
                  'email': 'joko@pln.co.id',
                  'no_telp': '089888009889',
                  'unit_kerja': 'Driver UP3 Magelang',
                  'nip': '',
                  'foto': 'driver_test.png',
                  'role': '3',
                  'kd_driver': 'A001',
                  'status_user': 'A',
                  'is_admin': false,
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );

      final reAuth = AuthState(authService: authServiceWithPhoto);
      final err2 = await reAuth.signInWithApi('joko', 'password');
      expect(err2, isNull);
      expect(reAuth.isDriver, isTrue);
      expect(reAuth.user!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/driver_test.png');
    });

    test('Admin: foto profil tersimpan di sesi dan tetap ada saat login kembali', () async {
      final fakeAuth = FakeAuthService();
      final admin = AdminAuthState(authService: fakeAuth);

      final err = await admin.signInWithApi(fakeAdmin, fakeAdminPassword);
      expect(err, isNull);
      expect(admin.isAdmin, isTrue);

      final updatedAdmin = admin.profile!.copyWith(avatarUrl: 'http://localhost/flutterpln-main/server/uploads/admin_test.png');
      admin.updateProfile(updatedAdmin);

      expect(admin.profile!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/admin_test.png');
      expect(SesiLoginStore.untukTest!.isi?['profil']?['avatar_url'], 'http://localhost/flutterpln-main/server/uploads/admin_test.png');

      admin.signOut();
      expect(admin.isSignedIn, isFalse);

      final authServiceWithPhoto = ApiAuthService(
        client: ApiClient(
          client: MockClient((request) async {
            return http.Response(
              jsonEncode({
                'success': true,
                'message': 'Login berhasil.',
                'data': {
                  'kd_user': 'USR001',
                  'nama': 'Admin',
                  'user': 'admin',
                  'email': 'admin@pln.co.id',
                  'no_telp': '0881 2345 6789',
                  'unit_kerja': 'UP3 Magelang',
                  'nip': '',
                  'foto': 'admin_test.png',
                  'role': '1',
                  'kd_driver': null,
                  'status_user': 'A',
                  'is_admin': true,
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );

      final reAdmin = AdminAuthState(authService: authServiceWithPhoto);
      final err2 = await reAdmin.signInWithApi('admin', 'password');
      expect(err2, isNull);
      expect(reAdmin.isAdmin, isTrue);
      expect(reAdmin.profile!.avatarUrl, 'http://localhost/flutterpln-main/server/uploads/admin_test.png');
    });
  });
}

/// Platform image_picker palsu: mengembalikan berkas yang sudah disiapkan
/// test tanpa membuka galeri sungguhan.
///
/// `getImage` dan `getImageFromSource` ikut di-override karena
/// `image_picker` memanggil `getImageFromSource`, yang pada kelas dasar
/// meneruskan ke `getImage`. Meng-override `pickImage` saja tidak cukup.
class _FakeImagePicker extends ImagePickerPlatform {
  _FakeImagePicker(this.files);

  List<XFile> files;
  int callCount = 0;
  ImageSource? sumberTerakhir;

  Future<XFile?> _ambil(ImageSource source) async {
    callCount++;
    sumberTerakhir = source;
    if (files.isEmpty) {
      return null;
    }
    return files.removeAt(0);
  }

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) => _ambil(source);

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) => _ambil(source);

  @override
  Future<PickedFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    final XFile? file = await _ambil(source);
    return file == null ? null : PickedFile(file.path);
  }

  @override
  Future<List<PickedFile>?> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    bool requestFullMetadata = true,
  }) async => null;
}

/// Platform image_picker asli, dipakai untuk mengembalikan kondisi setelah
/// test selesai.
class _RestoreImagePicker extends ImagePickerPlatform {}
