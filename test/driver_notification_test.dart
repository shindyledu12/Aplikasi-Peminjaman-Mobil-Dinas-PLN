// Pengujian area Driver: shell 4 menu, halaman Notifikasi, dan login role
// Driver.
//
// Yang diuji di sini:
// 1. Bottom navigation Driver membuka keempat menu dengan benar dan
//    halamannya tidak tertukar.
// 2. Ikon lonceng di Beranda membuka halaman Notifikasi yang SAMA dengan
//    tabnya, bukan halaman duplikat.
// 3. Filter kategori hanya menampilkan notifikasi kategori itu.
// 4. Tombol "Tandi Semua Dibaca" menandai seluruh notifikasi di server.
// 5. Notifikasi yang ditekan ditandai sudah dibaca lalu detailnya dibuka.
// 6. Waktu relatif dan empty state sesuai.
// 7. Data dibaca dari service (backend), bukan dari data dummy di halaman.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/app_notification.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_energy_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_home_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_notification_detail_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_notification_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_profile_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_shell_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_vehicle_page.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_notification_service.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';
import 'package:flutter_application_plnmobile/widgets/driver_bottom_navigation.dart';
import 'package:flutter_application_plnmobile/widgets/driver_category_filter.dart';

/// Akun Driver hasil login (role '3' + kd_driver).
const LoginResult _loginDriver = LoginResult(
  kdUser: 'DRV001',
  kdDriver: 'A001',
  nama: 'Joko',
  role: '3',
  isAdmin: false,
);

/// Akun user biasa, dipakai untuk memastikan tidak ikut masuk ke Driver.
const LoginResult _loginUser = LoginResult(
  kdUser: 'USR002',
  nama: 'Budi Santoso',
  role: '2',
  isAdmin: false,
);

AppNotification _notif(
  String id,
  NotificationType type, {
  bool isRead = false,
  String? kdPeminjaman,
  String judul = 'Judul',
  String deskripsi = 'Deskripsi',
  DateTime? dibuat,
}) => AppNotification(
  id: id,
  type: type,
  title: judul,
  description: deskripsi,
  time: '19 Oct 2026 - 07.37 WIB',
  isRead: isRead,
  createdAt: dibuat,
  kdPeminjaman: kdPeminjaman,
);

/// Service notifikasi versi test: mencatat penandaan baca.
class _NotifPalsu implements NotificationService {
  _NotifPalsu(this.items);

  final List<AppNotification> items;

  /// Id yang dikirim lewat [markAsRead].
  final List<String> ditandai = <String>[];

  /// Semua id yang dikirim lewat [markAllAsRead].
  List<String>? semuaDitandai;

  @override
  Future<DataResult<List<AppNotification>>> loadNotifications() async {
    return items.isEmpty ? const DataResult.empty() : DataResult.success(items);
  }

  @override
  Future<bool> markAsRead(String kdNotifikasi) async {
    ditandai.add(kdNotifikasi);
    return true;
  }

  @override
  Future<bool> markAllAsRead(List<String> ids) async {
    semuaDitandai = ids;
    return true;
  }
}

/// Chip filter untuk satu kategori.
Finder _chip(NotificationCategory kategori) =>
    find.byKey(ValueKey<String>('driver_filter_${kategori.name}'));

/// Service yang selalu gagal, untuk menguji penanganan error.
class _NotifGagal implements NotificationService {
  @override
  Future<DataResult<List<AppNotification>>> loadNotifications() async =>
      const DataResult.error('Gagal memuat notifikasi.');

  @override
  Future<bool> markAsRead(String kdNotifikasi) async => false;

  @override
  Future<bool> markAllAsRead(List<String> ids) async => false;
}

Widget _host(Widget child, {NotificationState? state, AuthState? auth}) =>
    LoanStateScope(
      state: LoanState(),
      child: DriverTaskStateScope(
        state: DriverTaskState(),
        child: NotificationStateScope(
          state: state ?? NotificationState(),
          child: AuthStateScope(
            state: auth ?? AuthState(),
            child: MaterialApp(home: child),
          ),
        ),
      ),
    );

/// AuthState yang sudah "login" sebagai Driver.
AuthState _authDriver() => AuthState()
  ..pulihkanSesi(<String, dynamic>{
    'tipe': 'driver',
    'kd_user': 'DRV001',
    'role': '3',
    'kd_driver': 'A001',
    'profil': <String, dynamic>{'name': 'Joko'},
  });

void main() {
  group('LoginResult', () {
    test('role 3 dikenali sebagai Driver, role lain bukan', () {
      expect(_loginDriver.isDriver, isTrue);
      expect(_loginDriver.kdDriver, 'A001');
      expect(_loginUser.isDriver, isFalse);
      expect(_loginUser.kdDriver, isNull);
    });

    test('sesi Driver dipulihkan sebagai Driver', () {
      final AuthState auth = _authDriver();

      expect(auth.isDriver, isTrue);
      expect(auth.kdDriver, 'A001');
      expect(auth.kdUser, 'DRV001');
    });

    test('sesi user biasa tidak menjadi Driver', () {
      final AuthState auth = AuthState()
        ..pulihkanSesi(<String, dynamic>{
          'tipe': 'user',
          'kd_user': 'USR002',
          'role': '2',
          'profil': <String, dynamic>{'name': 'Budi'},
        });

      expect(auth.isDriver, isFalse);
      expect(auth.kdDriver, isNull);
    });
  });

  group('Pembacaan notifikasi.php', () {
    // Bentuk JSON di bawah disalin apa adanya dari respons nyata
    // `notifikasi.php?kd_user=USR002` di backend, jadi test ini gagal kalau
    // ada field yang berubah dan pem parsley tidak ikut menyesuaikan.
    final String jsonNotifikasi = jsonEncode(<String, dynamic>{
      'success': true,
      'message': 'Notifikasi berhasil dimuat.',
      'data': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'NTF2026101902370501',
          'type': 'pengajuan_disetujui',
          'title': 'Peminjaman Disetujui',
          'description': 'Pengajuan peminjaman Avanza 2 Anda telah disetujui.',
          'time': '19 Oct 2026 - 07.37 WIB',
          'isRead': false,
          'created_at': '2026-10-19 07:37:05',
          'vehicle': <String, dynamic>{
            'type': 'Avanza 2',
            'plateNumber': 'AA 123 BW',
            'brand': 'Toyota Avanza 2',
          },
          'driver': <String, dynamic>{'name': 'Joko', 'phone': '089888009889'},
          'destination': 'Alun-Alun Wonosobo',
          'dateRange': '16 October 2026 - 20 October 2026',
        },
        <String, dynamic>{
          'id': 'NTF2026101303585302',
          'type': 'perjalanan_selesai',
          'title': 'Perjalanan Selesai',
          'description': 'Perjalanan selesai tanpa pengisian BBM.',
          'time': '13 Oct 2026 - 08.58 WIB',
          'isRead': true,
          'created_at': '2026-10-13 08:58:53',
          'vehicle': null,
          'driver': null,
          'destination': null,
          'dateRange': '',
        },
      ],
    });

    ApiNotificationService servicePalsu() => ApiNotificationService(
      kdUser: 'DRV001',
      client: ApiClient(
        client: MockClient(
          (http.Request _) async => http.Response(jsonNotifikasi, 200),
        ),
      ),
    );

    test('membaca field dari respons backend apa adanya', () async {
      final DataResult<List<AppNotification>> result = await servicePalsu()
          .loadNotifications();

      expect(result.isSuccess, isTrue);
      expect(result.data, hasLength(2));

      final AppNotification pertama = result.data!.first;
      expect(pertama.id, 'NTF2026101902370501');
      expect(pertama.title, 'Peminjaman Disetujui');
      expect(pertama.isRead, isFalse);
      expect(pertama.createdAt, DateTime(2026, 10, 19, 7, 37, 5));
      expect(pertama.vehicle?.plateNumber, 'AA 123 BW');
      expect(pertama.driver?.name, 'Joko');
      expect(pertama.destination, 'Alun-Alun Wonosobo');
      expect(pertama.dateRange, '16 October 2026 - 20 October 2026');
    });

    test('mengurutkan dari yang terbaru ke yang terlama', () async {
      final List<AppNotification> data =
          (await servicePalsu().loadNotifications()).data!;

      expect(
        data.map((AppNotification n) => n.createdAt),
        orderedEquals(<DateTime>[
          DateTime(2026, 10, 19, 7, 37, 5),
          DateTime(2026, 10, 13, 8, 58, 53),
        ]),
      );
    });

    test('setiap tipe dari backend masuk kategori yang tepat', () async {
      final List<AppNotification> data =
          (await servicePalsu().loadNotifications()).data!;

      expect(
        data.map((AppNotification n) => n.kategori),
        containsAll(<NotificationCategory>[
          NotificationCategory.pengisian,
          NotificationCategory.perjalanan,
        ]),
      );
    });

    test(
      'request memakai kd_user Driver supaya hanya notifikasi sendiri',
      () async {
        Uri? uriTerkirim;
        final service = ApiNotificationService(
          kdUser: 'DRV001',
          client: ApiClient(
            client: MockClient((http.Request request) async {
              uriTerkirim = request.url;
              return http.Response(jsonNotifikasi, 200);
            }),
          ),
        );

        await service.loadNotifications();

        expect(uriTerkirim!.path, endsWith('notifikasi.php'));
        expect(uriTerkirim!.queryParameters['kd_user'], 'DRV001');
      },
    );

    test('kegagalan server jadi pesan error yang bisa ditampilkan', () async {
      final service = ApiNotificationService(
        kdUser: 'DRV001',
        client: ApiClient(
          client: MockClient(
            (http.Request _) async => http.Response(
              jsonEncode(<String, dynamic>{
                'success': false,
                'message': 'Notifikasi tidak ditemukan.',
              }),
              404,
            ),
          ),
        ),
      );

      final DataResult<List<AppNotification>> result = await service
          .loadNotifications();

      expect(result.isError, isTrue);
      expect(result.errorMessage, isNotEmpty);
    });
  });

  group('Kategori notifikasi', () {
    test('setiap jenis notifikasi masuk satu kategori', () {
      expect(
        NotificationType.driverDitugaskan.kategori,
        NotificationCategory.penugasan,
      );
      expect(
        NotificationType.penugasanDiubah.kategori,
        NotificationCategory.penugasan,
      );
      expect(
        NotificationType.penugasanDibatalkan.kategori,
        NotificationCategory.penugasan,
      );
      expect(
        NotificationType.pengisianDisetujui.kategori,
        NotificationCategory.pengisian,
      );
      expect(
        NotificationType.pengisianDitolak.kategori,
        NotificationCategory.pengisian,
      );
      expect(
        NotificationType.perjalananSiap.kategori,
        NotificationCategory.perjalanan,
      );
      expect(
        NotificationType.perjalananSelesai.kategori,
        NotificationCategory.perjalanan,
      );
    });

    test('empat kategori sesuai permintaan', () {
      expect(NotificationCategory.values, hasLength(4));
      expect(
        NotificationCategory.values.map((c) => c.label),
        containsAll(<String>['Semua', 'Penugasan', 'Pengisian', 'Perjalanan']),
      );
    });
  });

  group('Waktu relatif notifikasi', () {
    test('menampilkan waktu relatif untuk notifikasi baru', () {
      final DateTime sekarang = DateTime.now();

      expect(
        _notif(
          'a',
          NotificationType.driverDitugaskan,
          dibuat: sekarang,
        ).waktuRelatif,
        'Baru saja',
      );
      expect(
        _notif(
          'b',
          NotificationType.driverDitugaskan,
          dibuat: sekarang.subtract(const Duration(minutes: 5)),
        ).waktuRelatif,
        '5 menit lalu',
      );
      expect(
        _notif(
          'c',
          NotificationType.driverDitugaskan,
          dibuat: sekarang.subtract(const Duration(hours: 3)),
        ).waktuRelatif,
        '3 jam lalu',
      );
      expect(
        _notif(
          'd',
          NotificationType.driverDitugaskan,
          dibuat: sekarang.subtract(const Duration(days: 2)),
        ).waktuRelatif,
        '2 hari lalu',
      );
    });

    test('notifikasi lama memakai tanggal dan jam', () {
      final String teks = _notif(
        'e',
        NotificationType.driverDitugaskan,
        dibuat: DateTime(2020, 10, 19, 7, 37),
      ).waktuRelatif;

      expect(teks, contains('2020'));
      expect(teks, contains('07.37'));
    });

    test('tanpa created_at jatuh ke waktu dari server', () {
      expect(
        _notif('f', NotificationType.driverDitugaskan).waktuRelatif,
        '19 Oct 2026 - 07.37 WIB',
      );
    });

    test('waktu di masa depan tidak jadi negatif', () {
      expect(
        _notif(
          'g',
          NotificationType.driverDitugaskan,
          dibuat: DateTime.now().add(const Duration(days: 1)),
        ).waktuRelatif,
        'Baru saja',
      );
    });
  });

  group('Halaman Notifikasi Driver', () {
    testWidgets('menampilkan judul, filter kategori, dan daftar', (
      tester,
    ) async {
      final _NotifPalsu service = _NotifPalsu(<AppNotification>[
        _notif(
          'NTF1',
          NotificationType.driverDitugaskan,
          judul: 'Penugasan Baru',
        ),
        _notif(
          'NTF2',
          NotificationType.pengisianDisetujui,
          judul: 'Pengisian Disetujui',
        ),
        _notif(
          'NTF3',
          NotificationType.perjalananSelesai,
          judul: 'Perjalanan Selesai',
        ),
      ]);

      await tester.pumpWidget(
        _host(DriverNotificationPage(service: service), auth: _authDriver()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notifikasi'), findsOneWidget);
      expect(find.byType(DriverCategoryFilter), findsOneWidget);
      expect(find.text('Penugasan Baru'), findsOneWidget);
      expect(find.text('Pengisian Disetujui'), findsOneWidget);
      expect(find.text('Perjalanan Selesai'), findsOneWidget);
      expect(find.text('Semua'), findsOneWidget);
    });

    testWidgets('filter kategori hanya menampilkan kategori itu', (
      tester,
    ) async {
      final NotificationState state = NotificationState();
      final _NotifPalsu service = _NotifPalsu(<AppNotification>[
        _notif(
          'NTF1',
          NotificationType.driverDitugaskan,
          judul: 'Penugasan Baru',
        ),
        _notif(
          'NTF2',
          NotificationType.pengisianDisetujui,
          judul: 'Pengisian Disetujui',
        ),
        _notif(
          'NTF3',
          NotificationType.perjalananSelesai,
          judul: 'Perjalanan Selesai',
        ),
      ]);

      await tester.pumpWidget(
        _host(
          DriverNotificationPage(service: service),
          state: state,
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      // Chip difilter lewat key-nya, bukan lewat teksnya: teks kategori
      // juga dipakai sebagai badge pada kartu notifikasi.
      await tester.tap(_chip(NotificationCategory.penugasan));
      await tester.pumpAndSettle();

      expect(find.text('Penugasan Baru'), findsOneWidget);
      expect(find.text('Pengisian Disetujui'), findsNothing);
      expect(find.text('Perjalanan Selesai'), findsNothing);
      expect(state.kategori, NotificationCategory.penugasan);

      await tester.tap(_chip(NotificationCategory.perjalanan));
      await tester.pumpAndSettle();

      expect(find.text('Penugasan Baru'), findsNothing);
      expect(find.text('Perjalanan Selesai'), findsOneWidget);
      expect(state.kategori, NotificationCategory.perjalanan);

      // Kembali ke Semua: semua kategori tampil lagi, dan tidak ada baris
      // yang terlewat dari salah satu kategori.
      await tester.tap(_chip(NotificationCategory.semua));
      await tester.pumpAndSettle();

      expect(find.text('Penugasan Baru'), findsOneWidget);
      expect(find.text('Pengisian Disetujui'), findsOneWidget);
      expect(find.text('Perjalanan Selesai'), findsOneWidget);
    });

    testWidgets('badge dan tombol Tandai Semua Dibaca', (tester) async {
      final NotificationState state = NotificationState();
      final _NotifPalsu service = _NotifPalsu(<AppNotification>[
        _notif('NTF1', NotificationType.driverDitugaskan),
        _notif('NTF2', NotificationType.perjalananSelesai, isRead: true),
      ]);

      await tester.pumpWidget(
        _host(
          DriverNotificationPage(service: service),
          state: state,
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      // Satu belum dibaca: badge '1' dan tombolnya aktif.
      expect(state.unreadCount, 1);
      expect(find.text('1'), findsWidgets);
      expect(find.text('Tandai Semua Dibaca'), findsOneWidget);

      await tester.tap(find.text('Tandai Semua Dibaca'));
      await tester.pumpAndSettle();

      expect(state.unreadCount, 0);
      expect(service.semuaDitandai, <String>['NTF1']);
      // Setelah semua dibaca, tombolnya hilang.
      expect(find.text('Tandai Semua Dibaca'), findsNothing);
    });

    testWidgets('notifikasi yang ditekan ditandai dibaca lalu detail dibuka', (
      tester,
    ) async {
      final NotificationState state = NotificationState();
      final _NotifPalsu service = _NotifPalsu(<AppNotification>[
        _notif(
          'NTF9',
          NotificationType.driverDitugaskan,
          kdPeminjaman: 'PJM202610160001',
          judul: 'Penugasan Baru',
          deskripsi: 'Anda ditugaskan mengendarai Alva N3 (B 334 CC).',
        ),
      ]);

      await tester.pumpWidget(
        _host(
          DriverNotificationPage(service: service),
          state: state,
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Penugasan Baru'));
      await tester.pumpAndSettle();

      // Ditandai sudah dibaca di server.
      expect(service.ditandai, contains('NTF9'));
      expect(
        state.notifications
            .firstWhere((AppNotification n) => n.id == 'NTF9')
            .isRead,
        isTrue,
      );

      // Membuka detail notifikasi itu, bukan daftar.
      expect(find.byType(DriverNotificationDetailPage), findsOneWidget);
      expect(find.text('Detail Notifikasi'), findsOneWidget);
      expect(find.text('Lihat Penugasan'), findsOneWidget);
      expect(find.text('PJM202610160001'), findsOneWidget);
    });

    testWidgets('empty state memakai ikon lonceng dan keterangan', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          DriverNotificationPage(service: _NotifPalsu(<AppNotification>[])),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Notifikasi'), findsWidgets);
      expect(
        find.text(
          'Notifikasi penugasan dan aktivitas Anda akan muncul di sini.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.notifications_none), findsWidgets);
      // Tanpa notifikasi tidak ada tombol tandai-all yang sia-sia.
      expect(find.text('Tandai Semua Dibaca'), findsNothing);
    });

    testWidgets('error dari server ditampilkan dengan tombol coba lagi', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          DriverNotificationPage(service: _NotifGagal()),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal memuat notifikasi.'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('halaman tidak overflow di layar sempit', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(
          DriverNotificationPage(
            service: _NotifPalsu(<AppNotification>[
              _notif(
                'NTF1',
                NotificationType.driverDitugaskan,
                judul:
                    'Penugasan Baru dengan judul yang cukup panjang untuk uji',
                deskripsi:
                    'Ringkasan penugasan yang panjang sekali supaya barisnya '
                    'memakai dua baris dan tidak boleh meluber keluar kartu.',
              ),
            ]),
          ),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('Shell Driver', () {
    testWidgets('bottom navigation membuka keempat menu', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(
          const DriverShellPage(),
          state: NotificationState(),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DriverBottomNavigation), findsOneWidget);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Kendaraan Saya'), findsOneWidget);
      expect(find.text('Pengisian Energi'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);

      // Notifikasi bukan tab;_notifikasi dibuka lewat lonceng di Beranda.
      expect(find.text('Notifikasi'), findsNothing);

      // Beranda
      expect(find.byType(DriverHomePage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('driver_nav_kendaraan')));
      await tester.pumpAndSettle();
      expect(find.byType(DriverVehiclePage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('driver_nav_pengisian')));
      await tester.pumpAndSettle();
      expect(find.byType(DriverEnergyPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('driver_nav_profil')));
      await tester.pumpAndSettle();
      expect(find.byType(DriverProfilePage), findsOneWidget);

      // Kembali ke Beranda tanpa halaman tertukar.
      await tester.tap(find.byKey(const ValueKey('driver_nav_beranda')));
      await tester.pumpAndSettle();
      expect(find.byType(DriverHomePage), findsOneWidget);
    });

    testWidgets('ikon lonceng di Beranda membuka halaman Notifikasi', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(
          const DriverShellPage(),
          state: NotificationState(),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      // Shell masih di Beranda.
      expect(find.byType(DriverHomePage), findsOneWidget);

      await tester.tap(find.byTooltip('Notifikasi'));
      await tester.pumpAndSettle();

      // Membuka halaman Notifikasi yang sama dengan yang dipakai ikon lonceng,
      // bukan membuat halaman notifikasi duplikat.
      expect(find.byType(DriverNotificationPage), findsOneWidget);
      expect(find.text('Notifikasi'), findsWidgets);
      // Shell tetap ada di bawah halaman notifikasi, jadi ini pushed route
      // dan bukan shell baru. `skipOffstage: false` dipakai karena shell
      // tertutupi route di atasnya.
      expect(find.byType(DriverShellPage, skipOffstage: false), findsOneWidget);
    });

    testWidgets('badge lonceng ikut turun setelah notifikasi dibaca', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final NotificationState state = NotificationState();
      ApiNotificationServiceBridge.override(
        _NotifPalsu(<AppNotification>[
          _notif(
            'NTF1',
            NotificationType.driverDitugaskan,
            judul: 'Penugasan Baru',
          ),
          _notif(
            'NTF2',
            NotificationType.perjalananSelesai,
            judul: 'Perjalanan Selesai',
          ),
        ]),
      );
      addTearDown(ApiNotificationServiceBridge.clear);

      await tester.pumpWidget(
        _host(const DriverShellPage(), state: state, auth: _authDriver()),
      );
      await tester.pumpAndSettle();

      expect(state.unreadCount, 2);
      // Badge '2' ada di lonceng Beranda.
      expect(find.text('2'), findsWidgets);

      await tester.tap(find.byTooltip('Notifikasi'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tandai Semua Dibaca'));
      await tester.pumpAndSettle();

      expect(state.unreadCount, 0);
    });
  });

  group('Halaman detail notifikasi Driver', () {
    testWidgets('hanya menampilkan data notifikasi itu', (tester) async {
      final AppNotification item = _notif(
        'NTF1',
        NotificationType.penugasanDiubah,
        kdPeminjaman: 'PJM202610160001',
        judul: 'Penugasan Diubah',
        deskripsi: 'Jadwal penugasan Anda berubah menjadi 20 Oct 2026.',
      );

      await tester.pumpWidget(
        _host(
          DriverNotificationDetailPage(notification: item),
          auth: _authDriver(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Penugasan Diubah'), findsOneWidget);
      expect(
        find.text('Jadwal penugasan Anda berubah menjadi 20 Oct 2026.'),
        findsOneWidget,
      );
      expect(find.text('PJM202610160001'), findsOneWidget);
      // Kategori penugasan, bukan perjalanan.
      expect(find.textContaining('Penugasan'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Jembatan kecil supaya test bisa menyuntikkan service ke
/// `ApiNotificationService` tanpa memanggil HTTP.
class ApiNotificationServiceBridge {
  static void override(NotificationService service) =>
      ApiNotificationService.testFactory = (_) => service;

  static void clear() => ApiNotificationService.testFactory = null;
}
